#ifndef YYJSON_CONTROL_H
#define YYJSON_CONTROL_H

#include <stddef.h>
#include <stdint.h>

void *control_yyjson_read_opts(char *dat, size_t len, uint32_t flg, const void *alc, void *err);
void *control_yyjson_incr_new(char *buf, size_t buf_len, uint32_t flg, const void *alc);
void *control_yyjson_incr_read(void *state, size_t len, void *err);
void control_yyjson_incr_free(void *state);
char *control_yyjson_write_opts(const void *doc, uint32_t flg, const void *alc, size_t *len, void *err);
void *control_yyjson_doc_mut_copy(void *doc, const void *alc);
void control_yyjson_mut_doc_free(void *doc);
void *control_yyjson_mut_doc_new(const void *alc);
void *control_yyjson_mut_doc_mut_copy(void *doc, const void *alc);
void *control_yyjson_merge_patch(void *doc, void *orig, void *patch);
void *control_yyjson_mut_merge_patch(void *doc, void *orig, void *patch);
char *control_yyjson_mut_write_opts(const void *doc, uint32_t flg, const void *alc, size_t *len, void *err);
void *control_yyjson_ptr_getn(void *val, const char *ptr, size_t len);
void *control_yyjson_mut_ptr_getn(void *val, const char *ptr, size_t len);
size_t tjson_replica_parse(int variant, uint8_t *work, uint64_t *vals);

#endif
