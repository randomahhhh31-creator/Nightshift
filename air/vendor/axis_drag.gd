extends RefCounted
# fbcosentino Aircraft.gd, extracted body-axis drag. See vendor license.
const AIR_DENSITY_RHO=1.225
static func drag(air_velocity_vector,DragFactor,AirDensity):
	var drag_intensity_vector
	drag_intensity_vector = Vector3(
		sign(-air_velocity_vector.x) * DragFactor.x * (AIR_DENSITY_RHO * air_velocity_vector.x*air_velocity_vector.x)/2,
		sign(-air_velocity_vector.y) * DragFactor.y * (AIR_DENSITY_RHO * air_velocity_vector.y*air_velocity_vector.y)/2,
		sign(-air_velocity_vector.z) * DragFactor.z * (AIR_DENSITY_RHO * air_velocity_vector.z*air_velocity_vector.z)/2
	) * AirDensity
	return drag_intensity_vector
