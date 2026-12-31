shader_type spatial;
// HS Godot: één reiziger. De houding wordt hier gemaakt, zodat honderden mensen weinig kosten.
// UV.x = deel (kleur), UV.y = ledemaat: 0 romp, 1 linkerbeen, 2 rechterbeen, 3 linkerarm, 4 rechterarm, 5 jaspand, 6 hoofd.
// Per persoon: COLOR = huid, haar, jas, broek (nummers / 32); INSTANCE_CUSTOM = fase, lopen, zitten, houding (0 gewoon, 1 telefoon, 2 koffer, 3 kijkt omhoog).
// Kijkrichting −z, voeten op 0, 1,75 m lang.

// HS-uniform (speler en mensen in het Technicentre): 0 = gewone kleren, 1 = machinist, 2 = conducteur, 3 = hesje en helm
uniform int pak = 0;
// eigen lichaam door eigen ogen: zonder hoofd en armen
uniform bool eigen = false;
varying vec3 stof;
varying flat int waar;
varying flat vec3 kleur;
varying flat float ruw;
varying flat float licht;

const vec3 HUID[8] = vec3[8](vec3(.93,.76,.66), vec3(.88,.68,.56), vec3(.80,.60,.46), vec3(.72,.51,.37), vec3(.58,.39,.27), vec3(.45,.30,.21), vec3(.34,.22,.16), vec3(.90,.71,.60));
const vec3 HAAR[8] = vec3[8](vec3(.09,.07,.06), vec3(.20,.13,.09), vec3(.33,.22,.13), vec3(.52,.38,.21), vec3(.74,.59,.36), vec3(.60,.60,.60), vec3(.45,.20,.10), vec3(.13,.10,.09));
const vec3 JAS[14] = vec3[14](vec3(.10,.12,.17), vec3(.16,.21,.34), vec3(.28,.29,.31), vec3(.44,.36,.27), vec3(.36,.12,.13), vec3(.15,.27,.23), vec3(.63,.57,.48), vec3(.08,.08,.09), vec3(.50,.24,.12), vec3(.24,.37,.48), vec3(.72,.70,.67), vec3(.62,.46,.14), vec3(.31,.21,.33), vec3(.33,.36,.25));
const vec3 BROEK[7] = vec3[7](vec3(.13,.17,.27), vec3(.09,.09,.11), vec3(.21,.27,.38), vec3(.29,.28,.27), vec3(.41,.35,.27), vec3(.16,.14,.13), vec3(.31,.38,.49));

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

// draai om een as langs x op hoogte h; positief = onderkant naar voren
void draai(inout vec3 p, inout vec3 n, vec3 as_, float a) {
	float c = cos(a), s = sin(a);
	vec3 q = p - as_;
	p = as_ + vec3(q.x, q.y * c - q.z * s, q.z * c + q.y * s);
	n = vec3(n.x, n.y * c - n.z * s, n.z * c + n.y * s);
}

void vertex() {
	int deel = int(UV.x + .5);
	int lid = int(UV.y + .5);
	float fase = INSTANCE_CUSTOM.x, loop = INSTANCE_CUSTOM.y, zit = INSTANCE_CUSTOM.z;
	int houding = int(INSTANCE_CUSTOM.w + .5);
	ivec4 nr = ivec4(COLOR * 32.0 + .5);

	stof = VERTEX;
	waar = deel + 16 * lid;
	kleur = lin(HUID[nr.x % 8]); ruw = .6; licht = 0.0;
	if (deel == 1) { kleur = lin(HAAR[nr.y % 8]); ruw = .55; }
	else if (deel == 2) { kleur = lin(JAS[nr.z % 14]); ruw = .85; }
	else if (deel == 3) { kleur = lin(BROEK[nr.w % 7]); ruw = .9; }
	else if (deel == 4) { kleur = lin(nr.w % 3 == 0 ? vec3(.62, .60, .57) : vec3(.12, .09, .08)); ruw = .5; }
	else if (deel == 5) { kleur = lin(JAS[(nr.z * 5 + nr.w * 3 + 4) % 14]); ruw = .8; }
	else if (deel == 6) { kleur = lin(JAS[(nr.z * 3 + 6) % 14]); ruw = .9; }
	else if (deel == 7) { kleur = vec3(.01); ruw = .2; licht = NORMAL.z > .5 ? 1.0 : 0.0; }
	else if (deel == 8) { kleur = vec3(.012, .009, .008); ruw = .15; }
	else if (deel == 10) { kleur = vec3(.40, .38, .36); ruw = .3; }
	else if (deel == 9) { kleur *= vec3(.72, .42, .40); }

	float stil = (1.0 - loop) * (1.0 - zit);
	float adem = sin(TIME * 1.5 + fase * 5.0);
	float zwaai = sin(TIME * .43 + fase * 9.0) * stil;
	vec3 p = VERTEX, n = NORMAL;

	// heup en knie per been; cos(fase) > 0 = het been zwaait naar voren
	float dijL = .42 * sin(fase) * loop + 1.45 * zit;
	float dijR = -.42 * sin(fase) * loop + 1.45 * zit;
	float knieL = (.10 + .95 * pow(max(0.0, cos(fase + .30)), 1.5)) * loop + 1.45 * zit + max(0.0, zwaai) * .10;
	float knieR = (.10 + .95 * pow(max(0.0, -cos(fase + .30)), 1.5)) * loop + 1.45 * zit + max(0.0, -zwaai) * .10;
	if (lid == 1 || lid == 2) {
		float x = lid == 1 ? -.088 : .088, dij = lid == 1 ? dijL : dijR, knie = lid == 1 ? knieL : knieR;
		draai(p, n, vec3(x, .09, .02), (knie * .55 - dij * .5) * loop * smoothstep(.13, .08, VERTEX.y));   // voet
		draai(p, n, vec3(x, .48, 0), -knie * smoothstep(.54, .42, VERTEX.y));
		draai(p, n, vec3(x, .92, 0), dij * smoothstep(.98, .84, VERTEX.y));
	} else if (lid == 5) {
		float a = mix(dijL, dijR, smoothstep(-.09, .09, VERTEX.x));
		draai(p, n, vec3(p.x, .92, 0), a * smoothstep(1.0, .74, VERTEX.y) * mix(.8, 1.0, zit));
	} else if (lid == 3 || lid == 4) {
		float k = lid == 3 ? -1.0 : 1.0;
		float arm = .38 * sin(fase) * k * loop + .30 * zit + .03 * stil;
		float elleboog = .28 * loop + .80 * zit + .14 * stil;
		if (lid == 4 && houding == 1) { arm = .42; elleboog = 1.72; }
		if (lid == 3 && houding == 2) { arm = -.52; elleboog = .05; }
		if (deel == 7 && houding != 1) p = vec3(.235, .82, 0);
		draai(p, n, vec3(p.x, 1.13, 0), elleboog * smoothstep(1.17, 1.09, VERTEX.y));
		draai(p, n, vec3(p.x, 1.40, 0), arm * smoothstep(1.47, 1.34, VERTEX.y));
	} else if (lid == 6) {
		float knik = houding == 1 ? .38 : (houding == 3 ? -.30 : .02 * adem);
		float kijk = sin(TIME * .31 + fase * 13.0) * sin(TIME * .17 + fase * 7.0);
		kijk = smoothstep(.25, .6, abs(kijk)) * sign(kijk) * .7 * (houding == 1 ? .1 : 1.0) * (1.0 - .7 * loop);
		float w = smoothstep(1.46, 1.54, VERTEX.y);
		draai(p, n, vec3(0, 1.52, .01), -knik * w);
		float c = cos(kijk * w), s = sin(kijk * w);
		p.xz = vec2(p.x * c + p.z * s, p.z * c - p.x * s);
		n.xz = vec2(n.x * c + n.z * s, n.z * c - n.x * s);
	}
	if (lid == 0 || lid >= 3) {
		// romp: ademen, licht voorover tijdens het lopen, schouders draaien tegen de heupen in
		float w = smoothstep(.95, 1.35, VERTEX.y);
		if (lid == 0) p.z -= adem * .003 * w;
		draai(p, n, vec3(p.x, .95, 0), -.045 * loop * w + .06 * zit * w);
		float tw = .10 * sin(fase) * loop * w;
		p.xz = vec2(p.x + p.z * tw, p.z - p.x * tw);
	}
	p.x += zwaai * .012 * smoothstep(0.1, 1.0, VERTEX.y) + .015 * cos(fase) * loop * smoothstep(.1, .9, VERTEX.y);
	// standvoet op de grond, en op de bank zitten
	p.y -= .92 * (1.0 - cos(.42 * sin(fase))) * loop + .35 * zit;
	if (eigen && (lid == 6 || lid == 3 || lid == 4 || VERTEX.y > 1.36)) p = vec3(0.0, .9, .3);
	VERTEX = p;
	NORMAL = normalize(n);
}

void fragment() {
	float ruw_ = 1.0;
	vec3 k = kleur;
	if (pak > 0) {
		int deel = waar % 16, lid = waar / 16;
		vec3 marine = lin(pak == 2 ? vec3(.10, .14, .28) : vec3(.13, .19, .37)), rood = lin(vec3(1.0, .255, .21)), blauw = lin(vec3(.30, .49, 1.0)), grijs = lin(vec3(.65, .66, .67));
		if (deel == 2) {
			k = marine;
			if (lid == 3 || lid == 4) {          // drie strepen op de mouw
				float h = stof.y - .885;
				if (h > 0.0 && h < .054) k = h < .018 ? grijs : (h < .036 ? blauw : rood);
			} else if (pak == 3 && stof.y > .86) {
				bool band = (stof.y > 1.0 && stof.y < 1.05) || (stof.y > 1.15 && stof.y < 1.20) || (abs(abs(stof.x) - .10) < .022 && stof.y > 1.20);
				k = band ? vec3(.75) : vec3(.90, .72, .02);
				if (band) ruw_ = .25;
			} else if (stof.z < 0.0 && stof.y > 1.24 && abs(stof.x) < (stof.y - 1.24) * .34) k = vec3(.82);   // overhemd
		}
		else if (deel == 3) k = lin(vec3(.07, .09, .16));
		else if (deel == 4) k = lid == 0 ? (stof.y > 1.15 ? (pak == 2 ? blauw : rood) : marine * .4) : vec3(.012);   // das en schoenen
		else if (deel == 5) k = pak == 3 ? vec3(.86) : marine;
	}
	ALBEDO = k;
	ROUGHNESS = min(ruw, ruw_);
	SPECULAR = .3;
	EMISSION = vec3(.55, .70, 1.0) * licht * .7 + k * .05;   // een beetje eigen licht: onder de kap is het erg donker
}
