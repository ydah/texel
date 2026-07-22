# frozen_string_literal: true

if ENV["TEXEL_DISABLE_NATIVE"] == "1"
  File.write(
    "Makefile",
    <<~MAKEFILE
      .PHONY: all install clean
      all:
      install:
      clean:
    MAKEFILE
  )
  exit
end

require "mkmf"

$CFLAGS = "#{$CFLAGS} -std=c99 -Wall -Wextra"
$CFLAGS = "#{$CFLAGS} -Wno-unused-function -Wno-sign-compare"

abort "texel requires a C99 compiler" unless try_compile(<<~C)
  #include <stdint.h>
  int main(void) { uint32_t value = 0; return (int)value; }
C

have_library("m", "sinf")

create_makefile("texel/texel_native")
