#include "shim.h"

#define STBI_FAILURE_USERMSG
#define STB_IMAGE_IMPLEMENTATION
#define STB_IMAGE_WRITE_IMPLEMENTATION
#define STB_IMAGE_RESIZE_IMPLEMENTATION
#include "vendor/stb_image.h"
#include "vendor/stb_image_write.h"
#include "vendor/stb_image_resize2.h"

unsigned char *
tx_load_u8(const void *buffer, int length, int *width, int *height,
           int *source_channels, int requested_channels, const char **error)
{
    unsigned char *pixels = stbi_load_from_memory(
        (const stbi_uc *)buffer, length, width, height, source_channels, requested_channels);
    if (pixels == NULL && error != NULL) {
        *error = stbi_failure_reason();
    }
    return pixels;
}

unsigned short *
tx_load_u16(const void *buffer, int length, int *width, int *height,
            int *source_channels, int requested_channels, const char **error)
{
    unsigned short *pixels = stbi_load_16_from_memory(
        (const stbi_uc *)buffer, length, width, height, source_channels, requested_channels);
    if (pixels == NULL && error != NULL) {
        *error = stbi_failure_reason();
    }
    return pixels;
}

float *
tx_load_f32(const void *buffer, int length, int *width, int *height,
            int *source_channels, int requested_channels, const char **error)
{
    float *pixels = stbi_loadf_from_memory(
        (const stbi_uc *)buffer, length, width, height, source_channels, requested_channels);
    if (pixels == NULL && error != NULL) {
        *error = stbi_failure_reason();
    }
    return pixels;
}

int
tx_info(const void *buffer, int length, int *width, int *height, int *channels)
{
    return stbi_info_from_memory((const stbi_uc *)buffer, length, width, height, channels);
}

int
tx_is_16_bit(const void *buffer, int length)
{
    return stbi_is_16_bit_from_memory((const stbi_uc *)buffer, length);
}

int
tx_is_hdr(const void *buffer, int length)
{
    return stbi_is_hdr_from_memory((const stbi_uc *)buffer, length);
}

void
tx_free(void *pixels)
{
    stbi_image_free(pixels);
}

int
tx_write(int format, tx_write_cb callback, void *user_data, int width, int height,
         int channels, const void *pixels, int quality_or_stride)
{
    switch (format) {
        case 0:
            return stbi_write_png_to_func(callback, user_data, width, height, channels,
                                          pixels, quality_or_stride);
        case 1:
            return stbi_write_jpg_to_func(callback, user_data, width, height, channels,
                                          pixels, quality_or_stride);
        case 2:
            return stbi_write_bmp_to_func(callback, user_data, width, height, channels, pixels);
        case 3:
            return stbi_write_tga_to_func(callback, user_data, width, height, channels, pixels);
        case 4:
            return stbi_write_hdr_to_func(callback, user_data, width, height, channels,
                                          (const float *)pixels);
        default:
            return 0;
    }
}

static stbir_pixel_layout
tx_pixel_layout(int channels, int premultiplied)
{
    switch (channels) {
        case 1:
            return STBIR_1CHANNEL;
        case 2:
            return premultiplied ? STBIR_RA_PM : STBIR_RA;
        case 3:
            return STBIR_RGB;
        case 4:
            return premultiplied ? STBIR_RGBA_PM : STBIR_RGBA;
        default:
            return STBIR_1CHANNEL;
    }
}

int
tx_resize(int dtype, int srgb, const void *source, int source_width, int source_height,
          void *destination, int width, int height, int channels, int filter, int edge,
          int premultiplied)
{
    stbir_datatype data_type;
    if (dtype == 0) {
        data_type = srgb ? STBIR_TYPE_UINT8_SRGB : STBIR_TYPE_UINT8;
    } else if (dtype == 1) {
        data_type = STBIR_TYPE_UINT16;
    } else if (dtype == 2) {
        data_type = STBIR_TYPE_FLOAT;
    } else {
        return 0;
    }

    return stbir_resize(source, source_width, source_height, 0,
                        destination, width, height, 0,
                        tx_pixel_layout(channels, premultiplied), data_type,
                        (stbir_edge)edge, (stbir_filter)filter) != NULL;
}
