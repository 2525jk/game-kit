// The comic look's iridescence, shared by the title ship's snow and the title logo: a pastel
// thin-film tint in a few posterized hue bands.

uniform float film_bands = 2.0;                // posterized hue bands

// A pastel thin-film colour for `phase` (any number: it cycles), cut into film_bands
// flat bands, the way the comic look's iridescence is.
vec3 thin_film(float phase) {
	float band = floor(fract(phase) * film_bands) / film_bands;
	return 0.62 + 0.38 * cos(TAU * (band + vec3(0.0, 0.33, 0.67)));
}

// `col` with `amount` of the thin film at `phase` in it.
vec3 iridesce(vec3 col, float phase, float amount) {
	return mix(col, thin_film(phase), amount);
}
