# Vendored stb headers

These headers are vendored from the public `nothings/stb` repository:

- `stb_image.h`
- `stb_image_write.h`
- `stb_image_resize2.h`

Each header includes its upstream Public Domain/MIT dual-license notice. Keeping
the headers in the gem makes the native extension build independent of system
packages.
