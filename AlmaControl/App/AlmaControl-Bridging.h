// La puerta C de la pieza que abre apps (Patches/quick-launch.rs de skydive-ios, con la lista de MandoApps.swift).
#include <stdbool.h>
#include <stdint.h>

uint64_t skydive_launch_begin(uint32_t target);
int32_t skydive_launch_poll(uint64_t request, bool clear);
bool skydive_launch_available(void);
