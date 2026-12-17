// The Horizon library (horizon/lodestone-horizon), built by the Build workflow.
#include <stdint.h>

/// Plays Horizon with a computer-style command line; returns its exit code when the game ends.
int32_t lodestone_horizon_main(int32_t argc, char *_Nonnull *_Nonnull argv);

// Input from the touch controls (Controls.swift), as keys and a mouse.
void lodestone_input_key(uint32_t code, _Bool pressed);
void lodestone_input_button(uint32_t button, _Bool pressed);
void lodestone_input_cursor(double x, double y);
void lodestone_input_look(double dx, double dy);
void lodestone_input_scroll(float lines);
_Bool lodestone_input_playing(void);
