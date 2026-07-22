#include "shim.h"

#include <math.h>
#include <string.h>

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

static float
tx_lanczos_kernel(float x, float scale, void *user_data)
{
    const float pi = 3.14159265358979323846f;
    (void)scale;
    (void)user_data;
    if (x < 0.0f) {
        x = -x;
    }
    if (x < 0.000001f) {
        return 1.0f;
    }
    if (x >= 3.0f) {
        return 0.0f;
    }
    return (sinf(pi * x) / (pi * x)) * (sinf((pi * x) / 3.0f) / ((pi * x) / 3.0f));
}

static float
tx_lanczos_support(float scale, void *user_data)
{
    (void)scale;
    (void)user_data;
    return 3.0f;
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

    if (filter == STBIR_FILTER_OTHER) {
        STBIR_RESIZE resize;
        stbir_resize_init(&resize, source, source_width, source_height, 0,
                          destination, width, height, 0,
                          tx_pixel_layout(channels, premultiplied), data_type);
        if (!stbir_set_edgemodes(&resize, (stbir_edge)edge, (stbir_edge)edge) ||
            !stbir_set_filter_callbacks(&resize,
                                        tx_lanczos_kernel, tx_lanczos_support,
                                        tx_lanczos_kernel, tx_lanczos_support)) {
            return 0;
        }
        return stbir_resize_extended(&resize);
    }

    return stbir_resize(source, source_width, source_height, 0,
                        destination, width, height, 0,
                        tx_pixel_layout(channels, premultiplied), data_type,
                        (stbir_edge)edge, (stbir_filter)filter) != NULL;
}

static uint16_t
tx_float_to_half(float value)
{
    union {
        float floating;
        uint32_t bits;
    } input;
    uint32_t sign;
    uint32_t exponent;
    uint32_t mantissa;
    int half_exponent;
    uint32_t half_mantissa;
    uint32_t remainder;
    int shift;

    input.floating = value;
    sign = (input.bits >> 16) & 0x8000u;
    exponent = (input.bits >> 23) & 0xffu;
    mantissa = input.bits & 0x7fffffu;

    if (exponent == 0xffu) {
        return (uint16_t)(sign | (mantissa == 0 ? 0x7c00u : 0x7e00u));
    }

    half_exponent = (int)exponent - 127 + 15;
    if (half_exponent >= 31) {
        return (uint16_t)(sign | 0x7c00u);
    }
    if (half_exponent <= 0) {
        if (half_exponent < -10) {
            return (uint16_t)sign;
        }
        mantissa |= 0x800000u;
        shift = 14 - half_exponent;
        half_mantissa = mantissa >> shift;
        remainder = mantissa & ((1u << shift) - 1u);
        if (remainder > (1u << (shift - 1)) ||
            (remainder == (1u << (shift - 1)) && (half_mantissa & 1u))) {
            half_mantissa += 1u;
        }
        return (uint16_t)(sign | half_mantissa);
    }

    half_mantissa = mantissa >> 13;
    remainder = mantissa & 0x1fffu;
    if (remainder > 0x1000u || (remainder == 0x1000u && (half_mantissa & 1u))) {
        half_mantissa += 1u;
        if (half_mantissa == 0x400u) {
            half_mantissa = 0;
            half_exponent += 1;
            if (half_exponent >= 31) {
                return (uint16_t)(sign | 0x7c00u);
            }
        }
    }
    return (uint16_t)(sign | ((uint32_t)half_exponent << 10) | half_mantissa);
}

void
tx_f32_to_f16(const void *source, uint16_t *destination, size_t count)
{
    const unsigned char *bytes = (const unsigned char *)source;
    size_t index;
    for (index = 0; index < count; index += 1) {
        float value;
        memcpy(&value, bytes + (index * sizeof(float)), sizeof(float));
        destination[index] = tx_float_to_half(value);
    }
}
