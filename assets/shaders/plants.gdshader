shader_type spatial;
render_mode cull_disabled;
// Grass tufts, reeds and flowers (Vegetation): the models' shader, drawn
// from both sides, so each blade is one sheet of triangles rather than two.
#define PLANTS
#include "res://assets/shaders/models_body.gdshaderinc"
