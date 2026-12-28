float light_path(vec3 currentPos,vec3 lightVector,float transmittance,float _darknessThreshhold){
float lightAccumulation=0.;
float _transmissionThreshhold=.02; float _lightDensityScale=1.2; int _maxLightSteps=2;
            vec3 lightRo = currentPos;
            for(int j = 0; j < _maxLightSteps; j++){
                lightRo += lightVector;

				if(transmittance < _transmissionThreshhold || outOfBoundsLight(lightRo)) break;

                float lightDensity = bank(lightRo);
                lightAccumulation += lightDensity * _lightDensityScale;
        }
float lightTransmission = exp(-lightAccumulation);
        float shadow = _darknessThreshhold + lightTransmission * (1.0 - _darknessThreshhold);
return shadow;
}
