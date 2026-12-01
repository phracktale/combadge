// Skald — boîtier insigne imprimable, format « écusson » (OpenSCAD)
//
// Trois pièces, toutes imprimables sans support :
//   tray  : la coque avant (face visible posée sur le plateau)
//   lid   : le couvercle arrière, vissé, qui porte trois aimants
//   plate : la contre-plaque aimantée, à glisser sous le vêtement
//
// Générer une pièce :   openscad -D 'part="tray"' -o tray.stl skald_badge.scad
// Vues de contrôle :    part = "assembly" (éclaté) ou "fitcheck" (collisions)
//
// Toutes les cotes sont en millimètres. Repère de la coque, insigne porté et vu
// de derrière (couvercle ôté) : X = largeur, Y = hauteur (prise USB en bas),
// Z = épaisseur (Z = 0 : face avant, posée sur le plateau d'impression).
//
// Plan de l'intérieur :
//
//   ┌───────────────────────────────────────────────────┐
//   │ micro I2S    ( zone tactile )   LED   interrupteur │  bande du haut
//   │                                 LED   vibreur      │
//   ├──────────┬────────────────────────────────┬────────┤
//   │   XIAO   │           batterie             │ fils   │
//   │  (USB ↓) │                                │        │
//   └──────────┴────────────────────────────────┴────────┘

part = "assembly";  // "tray", "lid", "plate", "assembly", "fitcheck"

// ---------------------------------------------------------------------------
// Composants — À VÉRIFIER AU PIED À COULISSE sur vos propres pièces
// ---------------------------------------------------------------------------

// XIAO ESP32-S3 Sense, caméra retirée. Monté carte Sense vers la face avant.
xiao_w = 17.8;      // largeur de la carte
xiao_l = 21.0;      // longueur de la carte (la prise USB-C dépasse d'un petit bout)
module_h = 9.0;     // épaisseur de l'empilement carte principale + carte Sense
usb_z = 4.7;        // centre de la prise USB-C au-dessus du fond intérieur de la coque

// Batterie LiPo « 102535 » (850 mAh), circuit de protection compris.
battery_l = 37.0;
battery_w = 25.5;
battery_t = 10.2;

// Module micro I2S. Le logement accepte un SPH0645 (16,7 × 12,7 mm) comme un
// INMP441 (disque de 14 mm) : indiquez le plus grand encombrement des deux.
mic_l = 16.7;
mic_w = 14.0;

led_d = 3.0;        // LED 3 mm
led_body_h = 4.3;   // hauteur du corps de la LED au-dessus de sa collerette
pad_d = 16;         // pastille tactile en ruban de cuivre
motor_d = 10;       // vibreur « pièce » 10 × 2,7 mm
magnet_d = 10;      // aimants néodyme 10 × 2 mm
magnet_t = 2;

// Interrupteur à glissière SS12D00 (corps 8,6 × 3,7 × 3,7 mm).
switch_l = 8.6;
switch_depth = 3.7;
switch_h = 3.7;

// ---------------------------------------------------------------------------
// Boîtier
// ---------------------------------------------------------------------------

wall = 1.6;         // parois latérales
face = 1.2;         // épaisseur de la face avant (traversée par le capteur tactile)
lid_t = 2.6;        // épaisseur du couvercle
fit = 0.2;          // jeu d'emboîtement ; augmentez-le si le couvercle force
chamfer = 0.8;      // arêtes adoucies
r_in = 3.4;         // rayon intérieur des angles

standoff = 0.8;     // le XIAO repose sur deux marches
rib = 1.2;          // épaisseur des nervures
rib_h = 6;          // hauteur des nervures de calage
lip_h = 1.2;        // hauteur de la lèvre de centrage du couvercle
bay_w = 6;          // travée des fils et du connecteur de la batterie
strip_h = 18.5;     // hauteur de la bande du haut
screw_pilot_d = 1.7;  // avant-trou pour vis autotaraudeuse M2
screw_clear_d = 2.4;
screw_head_d = 4.4;
boss_d = 5.2;

$fn = 64;
eps = 0.01;
sink = 0.2;         // profondeur d'ancrage des ajouts intérieurs dans le fond et les parois

// ---------------------------------------------------------------------------
// Cotes déduites (ne pas modifier)
// ---------------------------------------------------------------------------

in_h = max(module_h + standoff + 0.7, battery_t + 0.6);   // hauteur intérieure
xiao_slot = xiao_w + 0.6;
corner_gap = 2.0;                   // le XIAO ne peut pas aller dans l'angle arrondi
bat_slot_l = battery_l + 0.5;
bat_slot_w = battery_w + 0.5;
bat_gap = 0.6;                      // la batterie non plus

in_l = corner_gap + xiao_slot + rib + bat_slot_l + bay_w;
in_w = bat_gap + bat_slot_w + rib + strip_h;
out_l = in_l + 2 * wall;
out_w = in_w + 2 * wall;
r_out = r_in + wall;
z_top = face + in_h;                // dessus des parois = dessous du couvercle

x0 = -in_l / 2;                     // parois intérieures : gauche, droite, bas, haut
x1 = in_l / 2;
y0 = -in_w / 2;
y1 = in_w / 2;

xiao_x0 = x0 + corner_gap;
xiao_cx = xiao_x0 + xiao_slot / 2;
xiao_y0 = y0 + 0.2;                 // bord du XIAO côté prise USB
xiao_cy = xiao_y0 + xiao_l / 2;

bat_x0 = xiao_x0 + xiao_slot + rib;
bat_y0 = y0 + bat_gap;
bat_cx = bat_x0 + bat_slot_l / 2;
bat_cy = bat_y0 + bat_slot_w / 2;

strip_y0 = bat_y0 + bat_slot_w + rib;   // bas de la bande du haut

pad_pos = [0, strip_y0 + 9];            // la zone tactile, au milieu de la largeur
mic_slot_l = mic_l + 0.5;
mic_slot_w = mic_w + 0.6;
mic_pos = [x0 + 3 + mic_slot_l / 2, strip_y0 + strip_h / 2];
led_pos = [[12.5, strip_y0 + 5.0],      // LED verte (état), en bas
           [12.5, strip_y0 + 11.3]];    // LED rouge (enregistrement), en haut
motor_pos = [23, strip_y0 + 6.2];
switch_x = 19.5;

// Colonnes de vis : position, puis direction de la paroi à laquelle elles s'adossent.
boss_pos = [[x0 + 2.6, y0 + 25.4], [x1 - 2.95, y1 - 2.95], [x1 - 2.95, y0 + 2.95]];
boss_dir = [[-1, 0], [1, 1], [1, -1]];

magnet_pos = [[xiao_cx, xiao_cy], [bat_cx + 6, bat_cy], [pad_pos[0], pad_pos[1]]];

// ---------------------------------------------------------------------------
// Outils
// ---------------------------------------------------------------------------

module rounded_rect(l, w, r) {
    offset(r) square([l - 2 * r, w - 2 * r], center = true);
}

// Prisme à contour arrondi, avec un chanfrein sur son arête basse.
module chamfered_slab(l, w, r, h, c) {
    hull() {
        linear_extrude(eps) rounded_rect(l - 2 * c, w - 2 * c, r - c);
        translate([0, 0, c]) linear_extrude(h - c) rounded_rect(l, w, r);
    }
}

module cavity() {
    translate([0, 0, face]) linear_extrude(in_h + eps) rounded_rect(in_l, in_w, r_in);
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
        translate([x0 - sink, xiao_y0 + 3, 0]) cube([corner_gap + sink, xiao_l - 6, rib_h + sink]);
        translate([xiao_x0, xiao_y0 + 3, 0]) cube([1, xiao_l - 6, standoff + sink]);

        // Nervure entre le XIAO et la batterie, avec sa marche d'appui.
        translate([xiao_x0 + xiao_slot, y0 - sink, 0]) cube([rib, xiao_l + 1.7 + sink, rib_h + sink]);
        translate([xiao_x0 + xiao_slot - 1, xiao_y0 + 3, 0]) cube([1, xiao_l - 6, standoff + sink]);

        // Butées derrière le XIAO : elles encaissent l'effort quand on branche l'USB.
        stop_y = xiao_y0 + xiao_l + 0.3;
        translate([x0 - sink, stop_y, 0]) cube([corner_gap + 1.5 + sink, 1.5, rib_h + 2 + sink]);
        translate([xiao_x0 + xiao_slot - 1.5, stop_y, 0]) cube([1.5 + rib, 1.5, rib_h + 2 + sink]);

        // --- Batterie ---
        // Nervure au-dessus de la batterie : elle la sépare de la bande du haut.
        translate([xiao_x0 + xiao_slot, bat_y0 + bat_slot_w, 0])
            cube([rib + bat_slot_l, rib, rib_h + sink]);
        // Butée au bout de la batterie : la travée des fils reste libre.
        translate([bat_x0 + bat_slot_l, y0 - sink, 0]) cube([rib, 8 + sink, rib_h + sink]);

        // --- Bande du haut ---
        // Logement du micro : un muret autour du module, et un cadre sur lequel
        // il repose. Le cadre ferme une petite chambre au-dessus des ouïes.
        translate([mic_pos[0], mic_pos[1], 0]) {
            frame(mic_slot_l, mic_slot_w, 1, 2.4 + sink);
            frame(10.5, 9.5, 1, 0.6 + sink);
        }

        // Fourreaux des deux LED : la LED affleure la face avant.
        for (p = led_pos)
            translate([p[0], p[1], 0]) cylinder(d = led_d + 2.6, h = led_body_h - face + sink);

        // Logement de l'interrupteur, contre la paroi du haut.
        for (side = [-1, 1])
            translate([switch_x + side * (switch_l / 2 + 0.15 + rib / 2) - rib / 2, y1 - switch_depth, 0])
                cube([rib, switch_depth + sink, switch_h + sink]);

        // Repères de collage : pastille tactile et vibreur.
        translate([pad_pos[0], pad_pos[1], 0]) ring(pad_d + 1.2, 0.6, 0.4 + sink);
        translate([motor_pos[0], motor_pos[1], 0]) ring(motor_d + 1.2, 0.6, 0.4 + sink);

        // --- Colonnes de vis ---
        for (i = [0 : len(boss_pos) - 1]) boss(i, boss_d, in_h + sink);
    }
}

// Volume dans lequel les ajouts ont le droit d'exister : la cavité, agrandie de « sink ».
module features_envelope() {
    translate([0, 0, face - sink])
        linear_extrude(in_h + sink) rounded_rect(in_l + 2 * sink, in_w + 2 * sink, r_in + sink);
}

// Tout ce qui est percé dans la coque.
module tray_cutouts() {
    // Fenêtre de la prise USB-C, et dégagement extérieur pour le surmoulage du câble.
    translate([xiao_cx - 4.8, -out_w / 2 - 1, face + usb_z - 2.75]) cube([9.6, wall + 2, 5.5]);
    translate([xiao_cx - 6.75, -out_w / 2 - eps, face + usb_z - 4.25]) cube([13.5, 0.8, 8.5]);

    // Trous des LED.
    for (p = led_pos)
        translate([p[0], p[1], -1]) cylinder(d = led_d + 0.3, h = led_body_h + 2);

    // Avant-trous des vis.
    for (p = boss_pos)
        translate([p[0], p[1], z_top - 8.5]) cylinder(d = screw_pilot_d, h = 9);

    // Fente du levier de l'interrupteur.
    translate([switch_x - 2.3, y1 - 1, face + switch_h / 2 - 1.1]) cube([4.6, wall + 2, 2.2]);

    // Ouïes du micro : cinq fentes en forme d'onde sonore.
    slot_lengths = [3, 5.5, 8, 5.5, 3];
    for (i = [0 : 4])
        translate([mic_pos[0] + (i - 2) * 2, mic_pos[1], -1]) hull() {
            for (side = [-1, 1])
                translate([0, side * (slot_lengths[i] - 1) / 2, 0]) cylinder(d = 1, h = face + 2);
        }

    // Anneau gravé : repère tactile de la zone à tapoter.
    translate([pad_pos[0], pad_pos[1], -eps]) ring(pad_d + 3, 0.8, 0.4);
}

module tray() {
    difference() {
        union() {
            difference() {
                chamfered_slab(out_l, out_w, r_out, z_top, chamfer);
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
// Couvercle arrière (dessiné en place, au-dessus de la coque)
// ---------------------------------------------------------------------------

module lid() {
    difference() {
        union() {
            // Plaque, arête extérieure chanfreinée.
            translate([0, 0, z_top + lid_t]) mirror([0, 0, 1])
                chamfered_slab(out_l, out_w, r_out, lid_t, chamfer);

            // Lèvre de centrage, interrompue là où un composant monte jusqu'au couvercle.
            difference() {
                translate([0, 0, z_top - lip_h]) linear_extrude(lip_h + eps) difference() {
                    rounded_rect(in_l - 2 * fit, in_w - 2 * fit, r_in - fit);
                    rounded_rect(in_l - 2 * fit - 2 * rib, in_w - 2 * fit - 2 * rib, r_in - fit - rib);
                }
                // … au droit des colonnes de vis,
                translate([0, 0, z_top - lip_h - 1])
                    for (i = [0 : len(boss_pos) - 1]) boss(i, boss_d + 1, lip_h + 1);
                // … et le long du bord bas, occupé par le XIAO et la batterie.
                translate([xiao_x0 - 0.5, y0 - 1, z_top - lip_h - 1])
                    cube([xiao_slot + rib + bat_slot_l + 1, 4, lip_h + 1]);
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
    }
}

// ---------------------------------------------------------------------------
// Contre-plaque aimantée (sous le vêtement)
// ---------------------------------------------------------------------------

plate_t = 3.2;

module plate() {
    difference() {
        chamfered_slab(out_l - 6, out_w - 6, r_out - 2, plate_t, chamfer);
        for (p = magnet_pos)
            translate([p[0], p[1], plate_t - magnet_t - 0.1]) cylinder(d = magnet_d + 0.3, h = magnet_t + 1);
    }
}

// ---------------------------------------------------------------------------
// Composants factices, pour contrôler qu'ils tiennent dans le boîtier
// ---------------------------------------------------------------------------

module components() {
    // XIAO + carte Sense
    translate([xiao_cx - xiao_w / 2, xiao_y0, face + standoff]) cube([xiao_w, xiao_l, module_h]);
    // Batterie
    translate([bat_cx - battery_l / 2, bat_cy - battery_w / 2, face]) cube([battery_l, battery_w, battery_t]);
    // Micro : la carte du SPH0645 et le disque de l'INMP441, posés sur le cadre
    translate([mic_pos[0], mic_pos[1], face + 0.6]) {
        translate([-16.7 / 2, -12.7 / 2, 0]) cube([16.7, 12.7, 1.6]);
        cylinder(d = 14, h = 1.6);
    }
    // LED
    for (p = led_pos) {
        translate([p[0], p[1], 0]) cylinder(d = led_d, h = led_body_h);
        translate([p[0], p[1], led_body_h]) cylinder(d = led_d + 0.8, h = 1);
    }
    // Interrupteur
    translate([switch_x - switch_l / 2, y1 - switch_depth, face]) cube([switch_l, switch_depth, switch_h]);
    // Vibreur et pastille tactile
    translate([motor_pos[0], motor_pos[1], face]) cylinder(d = motor_d, h = 2.7);
    translate([pad_pos[0], pad_pos[1], face]) cylinder(d = pad_d, h = 0.1);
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
    color("SlateGray") translate([0, 0, 30]) plate();
}
