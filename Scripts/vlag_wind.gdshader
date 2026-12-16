shader_type canvas_item;

// De finishvlag wappert flink in de wind. De paal (links op de tekening) blijft staan: alleen het
// doek rechts van de paal golft, en aan de punt het meest. Alle beweging zit in de shader, dus er is
// geen script voor nodig. Werkt op de Sprite2D onder FinishFlag (Scenes/Game.tscn).
//
// Wil je hem rustiger of wilder? Dat stel je in de editor in: klik FinishFlag > FinishFlag aan en
// verzet bij Material de waarden golf (hoe ver het doek heen en weer gaat), snelheid (hoe snel de
// golven eroverheen lopen) en paal (vanaf hoe ver op de tekening het doek beweegt).

uniform float golf : hint_range(0.0, 0.20) = 0.085;    // hoe ver het doek heen en weer gaat (in UV)
uniform float snelheid : hint_range(0.0, 12.0) = 4.6;  // hoe snel de golven over het doek lopen
uniform float paal : hint_range(0.0, 0.9) = 0.30;      // vanaf deze UV.x (de paal) beweegt het doek

void fragment() {
	vec2 uv = UV;
	float doek = clamp((uv.x - paal) / max(1.0 - paal, 0.001), 0.0, 1.0);
	doek = doek * doek;    // bij de paal bijna niets, aan de punt het meest
	// Twee golven over elkaar: de grote klap van de wind en een kleinere rimpel erbovenop
	float wind = sin(uv.y * 7.0 + TIME * snelheid + uv.x * 3.0);
	float rimpel = sin(uv.y * 17.0 - TIME * snelheid * 1.7 + uv.x * 6.0) * 0.35;
	uv.x += (wind + rimpel) * golf * doek;
	// Het doek danst ook nog een beetje op en neer, aan de punt het meest
	uv.y += cos(uv.y * 6.0 - TIME * snelheid * 0.9) * golf * 0.5 * doek;
	COLOR = texture(TEXTURE, uv) * COLOR;
}

