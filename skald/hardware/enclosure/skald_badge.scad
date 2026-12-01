// Skald — boîtier insigne imprimable, format « insigne en pointe » (OpenSCAD)
//
// Cinq pièces, toutes imprimables sans support :
//   tray  : la coque avant (face visible posée sur le plateau)
//   lid   : le couvercle arrière, vissé ; il accepte les trois modes d'accroche
//   core  : le cœur lumineux, à imprimer en BLANC ou en TRANSLUCIDE
//   plate : accroche par aimants — la contre-plaque à glisser sous le vêtement
//   bail  : accroche en pendentif — la bélière, tenue par la vis de la pointe
// (L'accroche par épingle n'a pas de pièce à imprimer : une épingle de broche
//  du commerce se colle dans l'empreinte du couvercle.)
//
// Générer une pièce :   openscad -D 'part="tray"' -o tray.stl skald_badge.scad
// Vues de contrôle :    part = "assembly" (éclaté), "back" (dos monté) ou "fitcheck" (collisions)
//
// Toutes les cotes sont en millimètres. Repère : l'insigne est vu de derrière,
// couvercle ôté ; l'origine est l'angle intérieur en bas à gauche.
// X = largeur, Y = hauteur (prise USB en bas, pointe en haut), Z = épaisseur
// (Z = 0 : face avant, posée sur le plateau d'impression).
//
// Plan de l'intérieur :
//
//                    /\
//                   /  \            la pointe : vis, surplus de fil
//                  /    \
//        ┌────────┘      \
//        │ micro   ( cœur )│        le haut : micro, cœur lumineux tactile
//        ├───────┬─┬───────┤
//        │inter. │ │       │
//        │vibreur│ │batte- │
//        ├───────┤ │ rie   │        le bas : XIAO, couloir des fils, batterie
//        │ XIAO  │ │       │
//        │(USB ↓)│ │       │
//        └───────┴─┴───────┘

part = "assembly";  // "tray", "lid", "core", "plate", "bail", "assembly", "fitcheck"

// ---------------------------------------------------------------------------
// Composants — À VÉRIFIER AU PIED À COULISSE sur vos propres pièces
// ---------------------------------------------------------------------------

// XIAO ESP32-S3 Sense, caméra retirée. Monté carte Sense vers la face avant.
xiao_w = 17.8;      // largeur de la carte
xiao_l = 21.0;      // longueur de la carte (la prise USB-C dépasse d'un petit bout)
module_h = 9.0;     // épaisseur de l'empilement carte principale + carte Sense
usb_z = 4.7;        // centre de la prise USB-C au-dessus du fond intérieur de la coque

// Batterie LiPo « 102535 » (850 mAh), circuit de protection compris. Montée debout.
battery_l = 37.0;
battery_w = 25.5;
battery_t = 10.2;

// Module micro I2S. Le logement accepte un SPH0645 (16,7 × 12,7 mm) comme un
// INMP441 (disque de 14 mm) : indiquez le plus grand encombrement des deux.
mic_l = 16.7;
mic_w = 14.0;

led_d = 3.0;        // LED 3 mm
motor_d = 10;       // vibreur « pièce » 10 × 2,7 mm
// Aimants néodyme. Ceux du couvercle sont limités à 2 mm par son épaisseur ;
// ceux de la contre-plaque peuvent être plus épais, donc plus puissants.
magnet_d = 12;          // diamètre commun
magnet_t = 2;           // épaisseur des aimants du couvercle
plate_magnet_t = 4;     // épaisseur des aimants de la contre-plaque (ou deux de 2 mm empilés)

// Épingle de broche à coller (barrette de 32 mm, embase d'environ 5 mm de large).
pin_l = 32;
pin_w = 5;

// Interrupteur à glissière SS12D00 (corps 8,6 × 3,7 × 3,7 mm).
switch_l = 8.6;
switch_depth = 3.7;
switch_h = 3.7;

// ---------------------------------------------------------------------------
// Boîtier
// ---------------------------------------------------------------------------

wall = 1.6;         // parois latérales
face = 1.2;         // épaisseur de la face avant
lid_t = 2.6;        // épaisseur du couvercle
fit = 0.2;          // jeu d'emboîtement ; augmentez-le si le couvercle force
chamfer = 0.8;      // arêtes adoucies
r_in = 3.4;         // rayon intérieur des angles du bas

standoff = 0.8;     // le XIAO repose sur deux marches
rib = 1.2;          // épaisseur des nervures
rib_h = 6;          // hauteur des nervures de calage
lip_h = 1.2;        // hauteur de la lèvre de centrage du couvercle
corridor = 4.8;     // couloir des fils, entre le XIAO et la batterie
screw_pilot_d = 1.7;  // avant-trou pour vis autotaraudeuse M2
screw_clear_d = 2.4;
screw_head_d = 4.4;
boss_d = 5.2;

// Le cœur lumineux : une fenêtre ronde garnie d'une turbine, fermée de l'intérieur
// par une coupelle blanche qui diffuse la lumière des deux LED. L'électrode
// tactile est un anneau de cuivre collé autour de la fenêtre.
core_window_d = 12;   // diamètre de la fenêtre lumineuse
core_flange_d = 20;   // diamètre de la collerette de la coupelle (et de l'anneau de cuivre)
core_flange_t = 0.8;  // épaisseur de la coupelle devant les LED : c'est le diffuseur
core_recess = 0.4;    // la collerette et le cuivre s'encastrent dans la face
core_tube_h = 7;      // hauteur du fourreau qui tient les deux LED
core_hub_d = 4.4;     // moyeu de la turbine
blade_w = 1.2;        // largeur des cinq pales
wave_first = 18;      // rayon de la première onde gravée autour du cœur
wave_step = 7;        // écart entre deux ondes

$fn = 96;
eps = 0.01;
sink = 0.2;         // profondeur d'ancrage des ajouts intérieurs dans le fond et les parois

// ---------------------------------------------------------------------------
// Cotes déduites (ne pas modifier)
// ---------------------------------------------------------------------------

in_h = max(module_h + standoff + 0.7, battery_t + 0.6);   // hauteur intérieure
z_top = face + in_h;                // dessus des parois = dessous du couvercle

// Le bas : XIAO à gauche, couloir, batterie debout à droite.
xiao_slot = xiao_w + 0.6;
xiao_x0 = 2.0;                      // le XIAO ne peut pas aller dans l'angle arrondi
xiao_y0 = 0.2;                      // bord du XIAO côté prise USB
xiao_cx = xiao_x0 + xiao_slot / 2;
xiao_cy = xiao_y0 + xiao_l / 2;
rib_x = xiao_x0 + xiao_slot;        // nervure à droite du XIAO

bat_slot_w = battery_w + 0.5;
bat_slot_l = battery_l + 0.5;
bat_x0 = rib_x + rib + corridor;
bat_y0 = 0.6;
bat_cx = bat_x0 + bat_slot_w / 2;
bat_cy = bat_y0 + bat_slot_l / 2;

in_l = bat_x0 + bat_slot_w + 1.5;   // largeur intérieure
top_y0 = bat_y0 + bat_slot_l + rib; // début de la partie haute

// Le haut : micro à gauche, cœur à droite, pointe au-dessus du cœur.
core_pos = [in_l - 16.9, top_y0 + 12.2];
mic_slot_l = mic_l + 0.5;
mic_slot_w = mic_w + 0.6;
mic_pos = [3.5 + mic_slot_l / 2, top_y0 + 4.2 + mic_slot_w / 2];

// Entre le XIAO et le micro : vis, interrupteur (sur la paroi gauche), vibreur.
switch_y = 34.65;
motor_pos = [14.5, 34];

// Contour intérieur : l'enveloppe d'une série de cercles [x, y, rayon].
// Deux angles en bas, deux épaules, une pointe ; chaque épaule rejoint la
// pointe par une courbe légèrement bombée (voir outline()).
corner_left = [r_in, r_in, r_in];
corner_right = [in_l - r_in, r_in, r_in];
shoulder_left = [5, top_y0 + 16.7, 5];
shoulder_right = [in_l - 6, top_y0 + 14.7, 6];
tip = [core_pos[0] + 3, top_y0 + 40.7, 2.5];   // la pointe, un peu à droite du cœur
bulge = 3.5;                            // bombé des deux arêtes du haut
tip_y = tip[1] + tip[2];                // sommet intérieur de la pointe

// Colonnes de vis : position, puis direction de la paroi à laquelle elles s'adossent.
// La troisième, sous la pointe, se prolonge loin : elle remplit la pointe et la rend solide.
boss_pos = [[2.6, 25.8], [in_l - 2.6, top_y0 + 3.2], [tip[0], tip[1] - 6.5],
            [rib_x + rib + corridor / 2, 2.9]];
boss_dir = [[-1, 0], [1, 0], [0, 2.4], [0, -1]];

magnet_pos = [[xiao_cx, xiao_cy], [bat_cx, bat_cy], [27, top_y0 + 16.7]];

// Empreinte de l'épingle au dos du couvercle : horizontale, au-dessus du centre
// de gravité pour que l'insigne pende droit, entre les aimants et les vis.
pin_pos = [in_l / 2, top_y0 + 5.2];
pin_recess = 0.6;

// Bélière : une patte tenue par la vis de la pointe, terminée par un anneau.
bail_t = 2;             // épaisseur de la bélière
bail_w = 7;             // largeur de la patte
bail_reach = 15;        // distance entre la vis et le centre de l'anneau
bail_ring_d = 5;        // passage du cordon
bail_recess = 0.8;      // la patte s'encastre dans le couvercle : elle ne peut pas tourner

// ---------------------------------------------------------------------------
// Outils
// ---------------------------------------------------------------------------

// Point d'une courbe de Bézier allant de a à b, tirée vers le point c
// (t varie de 0 à 1). Chaque point est un cercle [x, y, rayon].
function bezier(a, c, b, t) = (1 - t) * (1 - t) * a + 2 * t * (1 - t) * c + t * t * b;

// Point de contrôle d'une arête bombée : le milieu de a et b, poussé vers
// l'extérieur (side = +1 : à gauche du sens de parcours, -1 : à droite).
function bulged(a, b, side) =
    let (dx = b[0] - a[0], dy = b[1] - a[1], len = sqrt(dx * dx + dy * dy))
    [(a[0] + b[0]) / 2 - side * bulge * dy / len,
     (a[1] + b[1]) / 2 + side * bulge * dx / len,
     (a[2] + b[2]) / 2];

// Contour de l'insigne, décalé de « delta » par rapport à la cavité
// (delta = wall : contour extérieur ; delta négatif : vers l'intérieur).
module outline(delta = 0) {
    left_control = bulged(shoulder_left, tip, 1);
    right_control = bulged(shoulder_right, tip, -1);
    offset(delta) hull() {
        for (c = [corner_left, corner_right]) translate([c[0], c[1]]) circle(c[2]);
        for (t = [0 : 0.05 : 1]) {
            l = bezier(shoulder_left, left_control, tip, t);
            translate([l[0], l[1]]) circle(l[2]);
            r = bezier(shoulder_right, right_control, tip, t);
            translate([r[0], r[1]]) circle(r[2]);
        }
    }
}

// Prisme au contour de l'insigne, avec un chanfrein sur son arête basse.
module chamfered_slab(delta, h, c) {
    hull() {
        linear_extrude(eps) outline(delta - c);
        translate([0, 0, c]) linear_extrude(h - c) outline(delta);
    }
}

module cavity() {
    translate([0, 0, face]) linear_extrude(in_h + eps) outline();
}

module ring(d, width, h) {
    difference() {
        cylinder(d = d + width, h = h);
        translate([0, 0, -eps]) cylinder(d = d - width, h = h + 2 * eps);
    }
}

// Cadre rectangulaire centré : dimensions intérieures, épaisseur, hauteur.
module frame(l, w, thickness, h) {
    linear_extrude(h) difference() {
        square([l + 2 * thickness, w + 2 * thickness], center = true);
        square([l, w], center = true);
    }
}

// Colonne numéro i, de diamètre d et de hauteur h, prolongée jusque dans sa paroi.
module boss(i, d, h) {
    hull() {
        translate([boss_pos[i][0], boss_pos[i][1], 0]) cylinder(d = d, h = h);
        translate([boss_pos[i][0] + 3 * boss_dir[i][0], boss_pos[i][1] + 3 * boss_dir[i][1], 0])
            cylinder(d = d, h = h);
    }
}

// ---------------------------------------------------------------------------
// Coque avant
// ---------------------------------------------------------------------------

// Tout ce qui est ajouté à l'intérieur de la coque. Chaque ajout mord de
// « sink » dans le fond et dans les parois : la coque reste d'un seul tenant.
module tray_inner_features() {
    translate([0, 0, face - sink]) {
        // --- XIAO ---
        // Cale côté paroi gauche, avec sa marche d'appui.
        translate([-sink, xiao_y0 + 3, 0]) cube([xiao_x0 + sink, xiao_l - 6, rib_h + sink]);
        translate([xiao_x0, xiao_y0 + 3, 0]) cube([1, xiao_l - 6, standoff + sink]);

        // Nervure à droite du XIAO, avec sa marche d'appui.
        translate([rib_x, -sink, 0]) cube([rib, xiao_l + 1.7 + sink, rib_h + sink]);
        translate([rib_x - 1, xiao_y0 + 3, 0]) cube([1, xiao_l - 6, standoff + sink]);

        // Butées derrière le XIAO : elles encaissent l'effort quand on branche l'USB.
        stop_y = xiao_y0 + xiao_l + 0.3;
        translate([-sink, stop_y, 0]) cube([xiao_x0 + 1.5 + sink, 1.5, rib_h + 2 + sink]);
        translate([rib_x - 1.5, stop_y, 0]) cube([1.5 + rib, 1.5, rib_h + 2 + sink]);

        // --- Batterie ---
        // Nervure au-dessus de la batterie, et taquet sur son flanc gauche.
        translate([bat_x0, bat_y0 + bat_slot_l, 0]) cube([bat_slot_w, rib, rib_h + sink]);
        translate([bat_x0 - rib, bat_y0 + bat_slot_l - 8, 0]) cube([rib, 8 + rib, rib_h + sink]);

        // --- Interrupteur (paroi gauche) et vibreur ---
        for (side = [-1, 1])
            translate([-sink, switch_y + side * (switch_l / 2 + 0.15 + rib / 2) - rib / 2, 0])
                cube([switch_depth + sink, rib, switch_h + sink]);
        translate([motor_pos[0], motor_pos[1], 0]) ring(motor_d + 1.2, 0.6, 0.4 + sink);

        // --- Micro ---
        // Un muret autour du module, et un cadre sur lequel il repose : le cadre
        // ferme une petite chambre au-dessus des ouïes.
        translate([mic_pos[0], mic_pos[1], 0]) {
            frame(mic_slot_l, mic_slot_w, 1, 2.4 + sink);
            frame(10.5, 9.5, 1, 0.6 + sink);
        }

        // --- Colonnes de vis ---
        for (i = [0 : len(boss_pos) - 1]) boss(i, boss_d, in_h + sink);
    }
}

// Volume dans lequel les ajouts ont le droit d'exister : la cavité, agrandie de « sink ».
module features_envelope() {
    translate([0, 0, face - sink]) linear_extrude(in_h + sink) outline(sink);
}

// La turbine du cœur : un moyeu et cinq pales qui en partent en biais.
// Elle reste en matière dans la fenêtre ; la lumière passe entre les pales.
module core_blades() {
    cylinder(d = core_hub_d, h = 0.6);
    for (angle = [18 : 72 : 359])
        rotate(angle) translate([0, core_hub_d / 2 - blade_w, 0]) cube([core_window_d / 2 + 1, blade_w, 0.6]);
}

// Tout ce qui est percé dans la coque.
module tray_cutouts() {
    // Fenêtre de la prise USB-C, et dégagement extérieur pour le surmoulage du câble.
    translate([xiao_cx - 4.8, -wall - 1, face + usb_z - 2.75]) cube([9.6, wall + 2, 5.5]);
    translate([xiao_cx - 6.75, -wall - eps, face + usb_z - 4.25]) cube([13.5, 0.8, 8.5]);

    // Avant-trous des vis.
    for (p = boss_pos)
        translate([p[0], p[1], z_top - 8.5]) cylinder(d = screw_pilot_d, h = 9);

    // Fente du levier de l'interrupteur, dans la paroi gauche.
    translate([-wall - 1, switch_y - 2.3, face + switch_h / 2 - 1.1]) cube([wall + 2, 4.6, 2.2]);

    // Ouïes du micro : cinq fentes en forme d'onde sonore.
    slot_lengths = [3, 5.5, 8, 5.5, 3];
    for (i = [0 : 4])
        translate([mic_pos[0] + (i - 2) * 2, mic_pos[1], -1]) hull() {
            for (side = [-1, 1])
                translate([0, side * (slot_lengths[i] - 1) / 2, 0]) cylinder(d = 1, h = face + 2);
        }

    // --- Le cœur ---
    translate([core_pos[0], core_pos[1], 0]) {
        // Fenêtre lumineuse, derrière une turbine à cinq pales.
        difference() {
            translate([0, 0, -1]) cylinder(d = core_window_d, h = face + 2);
            core_blades();
        }
        // Logement de la coupelle et de l'anneau de cuivre, avec une encoche
        // pour la languette où l'on soude le fil de l'électrode.
        translate([0, 0, face - core_recess]) {
            cylinder(d = core_flange_d + 0.6, h = core_recess + 1);
            translate([-core_flange_d / 2 - 4, -2.5, 0]) cube([6, 5, core_recess + 1]);
        }
        // Anneau gravé : repère tactile de la zone à tapoter.
        translate([0, 0, -eps]) ring(core_flange_d + 3, 0.8, 0.4);
    }

    // Filet gravé qui suit le contour de l'insigne.
    translate([0, 0, -eps]) linear_extrude(0.4) difference() {
        outline(wall - 3);
        outline(wall - 3.6);
    }

    // Ondes gravées : des cercles qui rayonnent depuis le cœur, arrêtés avant
    // le filet du contour et autour des ouïes du micro.
    translate([0, 0, -eps]) linear_extrude(0.4) intersection() {
        difference() {
            outline(wall - 5);
            translate([mic_pos[0], mic_pos[1]]) square([14, 13], center = true);
        }
        translate([core_pos[0], core_pos[1]])
            for (radius = [wave_first : wave_step : 90]) difference() {
                circle(r = radius + 0.3);
                circle(r = radius - 0.3);
            }
    }
}

module tray() {
    difference() {
        union() {
            difference() {
                chamfered_slab(wall, z_top, chamfer);
                cavity();
            }
            intersection() {
                tray_inner_features();
                features_envelope();
            }
        }
        tray_cutouts();
    }
}

// ---------------------------------------------------------------------------
// Cœur lumineux : coupelle à imprimer en blanc ou en translucide
// (dessinée posée sur le plateau, collerette en bas)
// ---------------------------------------------------------------------------

core_tube_id = 2 * (led_d + 0.8) + 0.2;   // deux LED de 3 mm côte à côte, collerettes comprises

module core() {
    cylinder(d = core_flange_d, h = core_flange_t);
    translate([0, 0, core_flange_t - eps]) difference() {
        cylinder(d = core_tube_id + 2.4, h = core_tube_h);
        cylinder(d = core_tube_id, h = core_tube_h + 1);
    }
}

// ---------------------------------------------------------------------------
// Couvercle arrière (dessiné en place, au-dessus de la coque)
// ---------------------------------------------------------------------------

module lid() {
    difference() {
        union() {
            // Plaque, arête extérieure chanfreinée.
            translate([0, 0, z_top + lid_t]) mirror([0, 0, 1]) chamfered_slab(wall, lid_t, chamfer);

            // Lèvre de centrage, interrompue là où un composant monte jusqu'au couvercle.
            difference() {
                translate([0, 0, z_top - lip_h]) linear_extrude(lip_h + eps) difference() {
                    outline(-fit);
                    outline(-fit - rib);
                }
                // … au droit des colonnes de vis,
                translate([0, 0, z_top - lip_h - 1])
                    for (i = [0 : len(boss_pos) - 1]) boss(i, boss_d + 1, lip_h + 1);
                // … et le long du bord bas, occupé par le XIAO et la batterie.
                translate([xiao_x0 - 0.5, -1, z_top - lip_h - 1]) cube([in_l - xiao_x0 - 0.5, 4.5, lip_h + 1]);
            }
        }

        // Passages des vis et logements des têtes.
        for (p = boss_pos) translate([p[0], p[1], 0]) {
            translate([0, 0, z_top - 1]) cylinder(d = screw_clear_d, h = lid_t + 2);
            translate([0, 0, z_top + lid_t - 1.4]) cylinder(d = screw_head_d, h = 2);
        }

        // Logements des aimants, ouverts vers l'intérieur.
        for (p = magnet_pos)
            translate([p[0], p[1], z_top - eps]) cylinder(d = magnet_d + 0.3, h = magnet_t + 0.1);

        // Empreinte de l'épingle de broche, au dos.
        translate([pin_pos[0], pin_pos[1], z_top + lid_t - pin_recess])
            linear_extrude(pin_recess + 1) square([pin_l + 2, pin_w + 1.5], center = true);

        // Empreinte de la patte de la bélière, au dos, autour de la vis de la pointe.
        translate([boss_pos[2][0], boss_pos[2][1], z_top + lid_t - bail_recess])
            linear_extrude(bail_recess + 1) offset(0.2) bail_tab();
    }
}

// ---------------------------------------------------------------------------
// Bélière (accroche en pendentif) — dessinée à plat, vis à l'origine
// ---------------------------------------------------------------------------

// La patte : de la vis jusqu'à l'anneau.
module bail_tab() {
    hull() {
        circle(d = bail_w);
        translate([0, bail_reach - bail_ring_d / 2 - 1]) circle(d = bail_w);
    }
}

module bail() {
    difference() {
        linear_extrude(bail_t) union() {
            bail_tab();
            translate([0, bail_reach]) circle(d = bail_ring_d + 4.5);
        }
        // Passage du cordon.
        translate([0, bail_reach, -1]) cylinder(d = bail_ring_d, h = bail_t + 2);
        // Passage de la vis et logement de sa tête.
        translate([0, 0, -1]) cylinder(d = screw_clear_d, h = bail_t + 2);
        translate([0, 0, bail_t - 1]) cylinder(d = screw_head_d, h = 2);
    }
}

// ---------------------------------------------------------------------------
// Contre-plaque aimantée (sous le vêtement)
// ---------------------------------------------------------------------------

plate_t = plate_magnet_t + 1.2;

// La contre-plaque s'imprime logements vers le haut, puis se porte RETOURNÉE,
// aimants face au couvercle. L'insigne n'étant pas symétrique, elle est donc
// dessinée en miroir : une fois retournée, son contour et ses aimants
// tombent en face de ceux du couvercle.
module plate() {
    mirror([1, 0, 0]) difference() {
        chamfered_slab(wall - 3, plate_t, chamfer);
        for (p = magnet_pos)
            translate([p[0], p[1], plate_t - plate_magnet_t - 0.1]) cylinder(d = magnet_d + 0.3, h = plate_magnet_t + 1);
    }
}

// La contre-plaque telle qu'elle est portée : retournée, derrière le tissu.
module plate_worn() {
    translate([0, 0, z_top + lid_t + 1.5 + plate_t]) rotate([0, 180, 0]) plate();
}

// ---------------------------------------------------------------------------
// Composants factices, pour contrôler qu'ils tiennent dans le boîtier
// ---------------------------------------------------------------------------

module components() {
    // XIAO + carte Sense
    translate([xiao_cx - xiao_w / 2, xiao_y0, face + standoff]) cube([xiao_w, xiao_l, module_h]);
    // Batterie, debout
    translate([bat_cx - battery_w / 2, bat_cy - battery_l / 2, face]) cube([battery_w, battery_l, battery_t]);
    // Micro : la carte du SPH0645 et le disque de l'INMP441, posés sur le cadre
    translate([mic_pos[0], mic_pos[1], face + 0.6]) {
        translate([-16.7 / 2, -12.7 / 2, 0]) cube([16.7, 12.7, 1.6]);
        cylinder(d = 14, h = 1.6);
    }
    // Interrupteur
    translate([0, switch_y - switch_l / 2, face]) cube([switch_depth, switch_l, switch_h]);
    // Vibreur
    translate([motor_pos[0], motor_pos[1], face]) cylinder(d = motor_d, h = 2.7);
    // Cœur lumineux en place, avec ses deux LED
    translate([core_pos[0], core_pos[1], face - core_recess]) {
        core();
        for (side = [-1, 1])
            translate([side * (led_d + 0.8) / 2, 0, core_flange_t + 2.5]) cylinder(d = led_d, h = 5.3);
    }
    // Aimants du couvercle
    for (p = magnet_pos) translate([p[0], p[1], z_top]) cylinder(d = magnet_d, h = magnet_t);
}

// ---------------------------------------------------------------------------
// Sorties
// ---------------------------------------------------------------------------

if (part == "tray") {
    tray();
} else if (part == "lid") {
    // Retourné : face extérieure sur le plateau.
    translate([0, 0, z_top + lid_t]) rotate([180, 0, 0]) lid();
} else if (part == "plate") {
    plate();
} else if (part == "core") {
    core();
} else if (part == "bail") {
    bail();
} else if (part == "back") {
    // Vue du dos, couvercle en place et bélière montée.
    color("SteelBlue") tray();
    color("LightSteelBlue") lid();
    color("Gold") translate([boss_pos[2][0], boss_pos[2][1], z_top + lid_t - bail_recess]) bail();
} else if (part == "poses") {
    // Cotes d'assemblage dont la visionneuse 3D a besoin. build.sh les
    // récupère et les range dans viewer/poses.json.
    echo(closed_z = z_top + lid_t,
         core = [core_pos[0], core_pos[1], face - core_recess],
         bail = [boss_pos[2][0], boss_pos[2][1], z_top + lid_t - bail_recess],
         plate_t = plate_t);
} else if (part == "fitcheck") {
    // Doit être vide : aucun composant ne traverse la matière du boîtier.
    intersection() {
        components();
        union() { tray(); lid(); }
    }
} else {
    // Vue éclatée, face avant vers le bas.
    color("SteelBlue") tray();
    color("Orange", 0.9) components();
    color("LightSteelBlue") translate([0, 0, 16]) lid();
    color("Gold") translate([boss_pos[2][0], boss_pos[2][1], z_top + lid_t - bail_recess + 22]) bail();
    color("SlateGray") translate([0, 0, 34]) plate_worn();
}
