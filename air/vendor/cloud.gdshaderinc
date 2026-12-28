float get_cloud_volume(in vec4 r_ori, in vec4 r_dir, in vec4 transform) {
	// Ray Position With Added Offset
	vec3 volume_transform = transform.xyz;
	volume_transform.y += wind_uplift * r_ori.w * 2.0;
	vec3 r_pos = (r_ori.xyz - volume_transform) + (r_dir.xyz * r_dir.w);
	// Get Current Volume Texture At Position (Add Scaling)
	return textureLod(cloud_volume_texture, r_pos.xyz / transform.w, 0.).x;
}

float ease_out_quad(float start, float end, float value){
	end -= start;
	return -end * value * (value - 2.0) + start;
}
