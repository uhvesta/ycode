// The app's main program, which Homebrew links as `ycode`. It runs Resources/bin/launch, as a script
// can't be signed as the main program anywhere but on a Mac.
#include <limits.h>
#include <mach-o/dyld.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(int count, char **given) {
    char path[PATH_MAX], real[PATH_MAX], script[PATH_MAX + 32];
    uint32_t size = sizeof path;
    char *dyn = NULL;
    char *exe = path;
    char **args = calloc((size_t)count + 2, sizeof *args);
    if (!args) return 127;
    if (_NSGetExecutablePath(path, &size) != 0) {
        dyn = malloc(size);
        if (!dyn || _NSGetExecutablePath(dyn, &size) != 0) {
            free(dyn);
            return 127;
        }
        exe = dyn;
    }
    if (!realpath(exe, real)) {
        free(dyn);
        return 127;
    }
    free(dyn);
    // Contents/MacOS/ycode, less its last two parts.
    for (int i = 0; i < 2; i++) {
        char *slash = strrchr(real, '/');
        if (!slash) return 127;
        *slash = 0;
    }
    snprintf(script, sizeof script, "%s/Resources/bin/launch", real);
    args[0] = "/bin/sh";
    args[1] = script;
    for (int i = 1; i < count; i++) args[i + 1] = given[i];
    execv(args[0], args);
    perror(script);
    return 127;
}
