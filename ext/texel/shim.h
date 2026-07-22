#ifndef TEXEL_SHIM_H
#define TEXEL_SHIM_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void tx_write_cb(void *user_data, void *data, int size);

unsigned char *tx_load_u8(const void *buffer, int length, int *width, int *height,
                          int *source_channels, int requested_channels, const char **error);
unsigned short *tx_load_u16(const void *buffer, int length, int *width, int *height,
                            int *source_channels, int requested_channels, const char **error);
float *tx_load_f32(const void *buffer, int length, int *width, int *height,
                   int *source_channels, int requested_channels, const char **error);
int tx_info(const void *buffer, int length, int *width, int *height, int *channels);
int tx_is_16_bit(const void *buffer, int length);
int tx_is_hdr(const void *buffer, int length);
void tx_free(void *pixels);

int tx_write(int format, tx_write_cb callback, void *user_data, int width, int height,
             int channels, const void *pixels, int quality_or_stride);
int tx_resize(int dtype, int srgb, const void *source, int source_width, int source_height,
              void *destination, int width, int height, int channels, int filter, int edge,
              int premultiplied);
void tx_f32_to_f16(const void *source, uint16_t *destination, size_t count);

#ifdef __cplusplus
}
#endif

#endif
