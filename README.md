immich-album-share
==================

Small script to check if you have shared all of your albums with a
given set of other users and automatically add the missing shares.  
Support ignoring selected albums from being automatically shared.

I need this because while I want to share >90% of all my photos with
the rest of the family, I don't want to enable partner share and
manually sharing each album with three other users is tedious.

Dependencies
------------

Has been written for and tested with immich 2.7.5.  
I have not yet updated to 3.0.x

Needs Perl with the `JSON`, `REST::Client` and `YAML` modules.

Setup
-----

1. copy `config.yaml.example` to `config.yaml` and edit to your needs
2. run `./immich-album-share.pl --help` for further information

Basic usage
-----------

1. run `./immich-album-share.pl --scan > somefile.yaml`
2. check `somefile.yaml` for any albums you don't want to share
3. if you don't want so share an album, add it to the ignore list in
   `config.yaml` so it will be ignored on both `--scan` and `--apply`
   actions (you can validate your edit by running
   `/immich-album-share.pl --scan` again: the album should not be
   included in the output any more)
4. run `./immich-album-share.pl --apply < somefile.yml` to share
   the albums that need to be shared

YOLO mode
---------

Warning: shares everything without manual intervention

* `./immich-album-share.pl --scan | ./immich-album-share.pl --apply`

Copyright
---------

immich-album-share - auto-share immich albums with multiple users  
Copyright (C) 2026  Christian Garbs <mitch@cgarbs.de>

Licensed under GNU GPL v3 (or later)

This program is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 2 of the License, or
(at your option) any later version.

This program is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with this program.  If not, see <http://www.gnu.org/licenses/>.
