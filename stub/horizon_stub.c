// Stands in for the Horizon library while it can't be built yet, so the app's screens still build
// and run. The real one is horizon/lodestone-horizon.
#include <stdint.h>
#include <stdio.h>

int32_t lodestone_horizon_main(int32_t argc, char **argv) {
    (void)argv;
    fprintf(stderr, "Horizon isn't in this build yet (%d arguments)\n", argc);
    return 1;
}
