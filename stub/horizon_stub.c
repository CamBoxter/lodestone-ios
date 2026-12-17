// Stands in for the Horizon library while it can't be built yet, so the app's screens still build
// and run. The real one is horizon/lodestone-horizon.
#include <stdint.h>
#include <stdio.h>

int32_t lodestone_horizon_main(int32_t argc, char **argv) {
    (void)argv;
    fprintf(stderr, "Horizon isn't in this build yet (%d arguments)\n", argc);
    return 1;
}

void lodestone_input_key(uint32_t code, _Bool pressed) { (void)code; (void)pressed; }
void lodestone_input_button(uint32_t button, _Bool pressed) { (void)button; (void)pressed; }
void lodestone_input_cursor(double x, double y) { (void)x; (void)y; }
void lodestone_input_look(double dx, double dy) { (void)dx; (void)dy; }
void lodestone_input_scroll(float lines) { (void)lines; }
_Bool lodestone_input_playing(void) { return 0; }
