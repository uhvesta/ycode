// What `@available` calls. Clang's runtime for Macs has this, and a clang for Linux comes without it.
#include <stdbool.h>
#include <stdint.h>

typedef struct { uint32_t platform, version; } Build;
extern bool _availability_version_check(uint32_t count, const Build *builds);

__attribute__((visibility("hidden"))) int32_t __isPlatformVersionAtLeast(uint32_t platform, uint32_t major, uint32_t minor, uint32_t patch) {
    Build want = {platform, major << 16 | minor << 8 | patch};
    return _availability_version_check(1, &want);
}
