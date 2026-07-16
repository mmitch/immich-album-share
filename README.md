immich-album-share
==================

Small script to check if you have shared all of your albums with a
given set of other users.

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
2. run `./immich-album-share.pl -h` for further information

Basic usage
-----------

1. run `./immich-album-share.pl --scan > somefile.yaml`
2. check `somefile.yaml` for any albums you don't want to share
3. if you don't want so share an album, remove it from `samefile.yaml`
   so it won't be shared on `--apply` and also add it to the ignore
   list in `config.yaml` so it will not show up in the next `--scan`
4. run `./immich-album-share.pl --apply < somefile.yml` to share
   the albums that need to be shared

YOLO mode
---------

Warning: shares everything without manual intervention

* `./immich-album-share.pl --scan | ./immich-album-share.pl --apply`
