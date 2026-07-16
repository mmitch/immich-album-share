#!/usr/bin/perl
#
# immich-album-share - auto-share immich albums with multiple users
# Copyright (C) 2026  Christian Garbs <mitch@cgarbs.de>
#
# Licensed under GNU GPL v3 (or later)
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 2 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <http://www.gnu.org/licenses/>.

use strict;
use warnings;

use autodie;
use JSON;
use REST::Client;
use YAML qw(Dump Load LoadFile);

use constant HELP_TEXT => qq{
usage:
  $0 [ MODE ]

available MODEs are:
  -h, --help    show this help text
  --scan        generate YAML with status about missing shares
  --apply       feed YAML on stdin to add the missing shares

when no MODE is given, use --scan as default

Review the generated YAML manually before you apply it it.
If you don't want to share some albums, remove them from
the YAML and add them to the config.yaml to be ignored
in the future.

};

use constant SHARED_USER_ROLE => 'viewer';

### configuration

my $conffile = 'config.yaml';

### parse configuration

sub ensure_set($$) {
    my ($value, $path) = @_;

    die "'$path' is missing in configuration" unless defined $value;
    die "'$path' is empty in configuration"   unless $value;
}

sub ensure_hashref($$) {
    my ($value, $path) = @_;

    ensure_set($value, $path);
    die "'$path' is no Object" unless ref($value) eq 'HASH';
}

sub ensure_arrayref($$) {
    my ($value, $path) = @_;

    ensure_set($value, $path);
    die "'$path' is no Array" unless ref($value) eq 'ARRAY';
}

sub ensure_string($$) {
    my ($value, $path) = @_;

    ensure_set($value, $path);
    die "'$path' is no String" unless ref($value) eq '';
}

sub validate_config($) {
    my ($config) = @_;

    # check mandatory fields
    
    ensure_hashref($config->{server}, '$.server');
    ensure_string($config->{server}->{api_key}, '$.server.api_key');
    ensure_string($config->{server}->{base_url}, '$.server.base_url');

    ensure_hashref($config->{users}, '$.users');
    ensure_arrayref($config->{users}->{expected}, '$.users.expected');

    my @users = @{$config->{users}->{expected}};
    for my $i (0 .. $#users) {
	ensure_hashref($config->{users}->{expected}->[$i], "\$.users.expected[$i]");
	ensure_string($config->{users}->{expected}->[$i]->{id}, "\$.users.expected[$i].id");
	ensure_string($config->{users}->{expected}->[$i]->{name}, "\$.users.expected[$i].name");
    }

    # check optional fields
    if (exists $config->{albums}->{ignore}) {
	ensure_arrayref($config->{albums}->{ignore}, '$.albums.ignore');

	my @ignored_albums = @{$config->{albums}->{ignore}};
	for my $i (0 .. $#ignored_albums) {
	    ensure_hashref($config->{albums}->{ignore}->[$i], "\$.albums.ignore[$i]");
	    ensure_string($config->{albums}->{ignore}->[$i]->{id}, "\$.albums.ignore[$i].id");
	    ensure_string($config->{albums}->{ignore}->[$i]->{name}, "\$.albums.ignore[$i].name");
	}
    }
    
    return $config;
}

sub read_config($) {
    my ($filename) = @_;

    my $config = LoadFile($filename);

    return validate_config($config);
}

### REST

sub create_rest_client($) {
    my ($config) = @_;

    my $base_url = $config->{server}->{base_url};
    die "API base url is missing expected protocol: $base_url" unless $base_url =~ qr{^https?://};
    warn "API base url uses plain HTTP without encryption, your API key might leak" if $base_url =~ qr{^http://};

    my $client = REST::Client->new(
	{
	    'host' => "$base_url/api"
	});
    $client->addHeader('Accept', 'application/json');
    $client->addHeader('x-api-key', $config->{server}->{api_key});
    return $client;
}

sub ensure_success($) {
    my ($client) = @_;

    my $http_statuscode = $client->responseCode();
    if ($http_statuscode != 200) {
	warn JSON->new->pretty->encode(from_json($client->responseContent())) . "\n";
	die "unexpected HTTP response: $http_statuscode";
    }
}

### API mappers

sub map_from_user($) { # AlbumUserResponseDto
    my ($user) = @_;

    return {
	'id' => $user->{user}->{id},
	    'name' => $user->{user}->{name},
    }
}
    
sub map_from_users($) { # AlbumUserResponseDto[]
    my ($users) = @_;
    
    my @mapped = map { map_from_user($_) } @{$users};
    return \@mapped;
}

sub map_from_album($) { # AlbumResponseDto
    my ($album) = @_;

    return {
	'id' => $album->{id},
	    'name' => $album->{albumName},
	    'users' => map_from_users($album->{albumUsers}),
    };
}

sub map_from_albums($) { # AlbumResponseDto[]
    my ($albums) = @_;

    my @mapped = map { map_from_album($_) } @{$albums};
    return \@mapped;
}

sub map_to_additional_user($) { # AlbumUserAddDto
    my ($user) = @_;

    return {
	'userId' => $user->{id},
	    'role' => SHARED_USER_ROLE,
    };
}

sub map_to_additional_users($) { # AlbumUserAddDto[]
    my ($users) = @_;

    my @mapped = map { map_to_additional_user($_) } @{$users};
    return \@mapped;
}

### API interaction

sub GET_get_own_albums($) {
    my ($client) = @_;

    $client->GET('/albums?isOwned=true');
    ensure_success($client);

    my $albums = from_json($client->responseContent());
    die "response contains no ARRAYREF" unless ref($albums) eq 'ARRAY';

    return map_from_albums($albums);
}

sub PUT_add_users_to_album($$$) {
    my ($client, $album_id, $users) = @_;

    my $request = {
	'albumUsers' => map_to_additional_users($users),
    };

    my $json = to_json($request);

    $client->PUT("/albums/$album_id/users", $json, { 'Content-Type' => 'application/json'});
    ensure_success($client);
}

### functionality

sub map_to_missing_users($$) {
    my ($config, $album) = @_;

    my @missing = @{$config->{users}->{expected}};
    my $orig_size = scalar @missing;
    my @current_shares = @{$album->{users}};
    foreach my $user (@current_shares) {
	@missing = grep { $_->{id} ne $user->{id} }  @missing;
    }
    
    return {
	'id' => $album->{id},
	    'name' => $album->{name},
	    'missing' => \@missing,
	    'none' => ($orig_size == scalar @missing),
    };
}

sub filter_missing_shares($$) {
    my ($config, $albums) = @_;

    my @mapped = map { map_to_missing_users($config, $_) } @{$albums};
    my @filtered = grep { @{$_->{missing}} } @mapped; # remove empty missing user lists
    return \@filtered;
}

sub get_missing_shares($$) {
    my ($config, $client) = @_;

    my $albums = GET_get_own_albums($client);
    return filter_missing_shares($config, $albums);
}

sub remove_ignored_albums($$) {
    my ($config, $missing) = @_;

    my %ignored_ids = map { $_->{id} => 1 } @{$config->{albums}->{ignore}};

    my @missing_filtered = grep { ! exists $ignored_ids{ $_->{id} } } @{$missing};
    return \@missing_filtered;
};

sub write_missing_status($) {
    my ($missing) = @_;

    my %output;

    foreach my $album (@{$missing}) {
	if ($album->{none}) {
	    push @{$output{COMPLETELY_MISSING}}, {
		"id" => $album->{id},
		    "name" => $album->{name},
	    }
	} else {
	    push @{$output{partial_missing}}, {
		"id" => $album->{id},
		    "name" => $album->{name},
		    "missing" => $album->{missing},
	    }
	}
    }

    print Dump(\%output);
}

sub read_yaml_from_stdin() {
    local $/ = ''; # slurp mode
    my $yaml = <>;

    return Load($yaml);
}

sub add_users_to_album($$) {
    my ($client, $missing) = @_;

    PUT_add_users_to_album($client, $missing->{id}, $missing->{missing});

    my @names = map { $_->{name} } @{$missing->{missing}};

    printf "added users [ %s ] to album '%s'\n",
	join(', ', @names),
	$missing->{name};
}

sub add_missing_users($$) {
    my ($client, $missing) = @_;

    add_users_to_album($client, $_) foreach @{$missing};
}

sub share_album($$$) {
    my ($client, $missing, $album) = @_;

    PUT_add_users_to_album($client, $album->{id}, $missing);

    my @names = map { $_->{name} } @{$missing};

    printf "new share with [ %s ] for album '%s'\n",
	join(', ', @names),
	$album->{name};
}

sub share_albums($$$) {
    my ($config, $client, $albums) = @_;

    my $missing = $config->{users}->{expected};

    share_album($client, $missing, $_) foreach @{$albums};
}

### action modes

sub show_help() {
    print HELP_TEXT;
    exit 0;
}

sub scan_albums() {
    my $config = read_config($conffile);
    my $client = create_rest_client($config);

    my $missing = get_missing_shares($config, $client);
    my $missing_filtered = remove_ignored_albums($config, $missing);
    write_missing_status($missing_filtered);
}

sub apply_changes() {
    my $config = read_config($conffile);
    my $client = create_rest_client($config);

    my $actions = read_yaml_from_stdin();
    
    my $completely_missing_filtered = remove_ignored_albums($config, $actions->{COMPLETELY_MISSING});
    my $partial_missing_filtered = remove_ignored_albums($config, $actions->{partial_missing});

    share_albums($config, $client, $completely_missing_filtered);
    add_missing_users($client, $partial_missing_filtered);
}

### commandline handling

my $mode = shift @ARGV // '';

if ($mode eq '-h' or $mode eq '--help') {
    show_help();
}
elsif ($mode eq '--scan' or $mode eq '') {
    scan_albums();
}
elsif ($mode eq '--apply') {
    apply_changes();
}
else {
    die "unknown MODE: $mode";
}
