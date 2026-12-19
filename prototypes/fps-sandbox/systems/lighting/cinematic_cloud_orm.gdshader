shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://systems/lighting/cinematic_orm_surface.gdshaderinc"
#define CLOUD_ORM_BRDF
#include "res://systems/lighting/cinematic_cloud_direct.gdshaderinc"
