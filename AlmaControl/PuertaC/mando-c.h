// La puerta C de las piezas en Rust: la que abre apps (Patches/quick-launch.rs de skydive-ios, con la lista de
// MandoApps.swift) y la nuestra que prepara el iPhone (Herramientas/alma_preparar.rs).
#include <stdbool.h>
#include <stdint.h>

uint64_t skydive_launch_begin(uint32_t target);
int32_t skydive_launch_poll(uint64_t request, bool clear);
bool skydive_launch_available(void);

bool alma_preparar_carpeta(const char *ruta);
int32_t alma_preparar_estado(void);
int32_t alma_preparar_faltan(void);
int32_t alma_preparar_error(void);
