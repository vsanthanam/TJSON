#include "rename.h"
#include "../CYYJSON/yyjson.c"

void *control_yyjson_ptr_getn(void *val, const char *ptr, size_t len) {
    return yyjson_ptr_getn((yyjson_val *)val, ptr, len);
}

void *control_yyjson_mut_ptr_getn(void *val, const char *ptr, size_t len) {
    return yyjson_mut_ptr_getn((yyjson_mut_val *)val, ptr, len);
}
