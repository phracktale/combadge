// Skald — boîtier insigne imprimable (OpenSCAD)
//
// Trois pièces, toutes imprimables sans support :
//   tray  : la coque avant (face visible posée sur le plateau)
//   lid   : le couvercle arrière, vissé, qui porte deux aimants
//   plate : la contre-plaque aimantée, à glisser sous le vêtement
//
// Générer une pièce :   openscad -D 'part="tray"' -o tray.stl skald_badge.scad
// Vues de contrôle :    part = "assembly" (éclaté) ou "fitcheck" (collisions)
//
// Toutes les cotes sont en millimètres. Repère de la coque : X = longueur,
// Y = hauteur de l'insigne porté (prise USB vers le bas, -Y), Z = épaisseur
// (Z = 0 : face avant, posée sur le plateau d'impression).

part = "assembly";  // "tray", "lid", "plate", "assembly", "fitcheck"

// ---------------------------------------------------------------------------
// Composants — À VÉRIFIER AU PIED À COULISSE sur vos propres pièces
// ---------------------------------------------------------------------------

// XIAO ESP32-S3 Sense, caméra retirée. Monté micro vers la face avant.
xiao_w = 17.8;      // largeur de la carte
xiao_l = 21.0;      // longueur de la carte (la prise USB-C dépasse d'un petit bout)
module_h = 9.0;     // épaisseur de l'empilement carte principale + carte Sense
usb_z = 4.7;        // centre de la prise USB-C au-dessus du fond intérieur de la coque

// Batterie LiPo « 402535 » (400 mAh). Changez ces trois cotes pour un autre modèle.
battery_l = 36.5;
battery_w = 25.5;
battery_t = 4.5;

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

standoff = 0.8;     // le XIAO repose sur deux marches : le micro ne touche pas la face
rib = 1.2;          // épaisseur des nervures
rib_h = 6;          // hauteur des nervures qui calent le XIAO
lip_h = 1.2;        // hauteur de la lèvre de centrage du couvercle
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

in_h = module_h + standoff + 0.7;   // hauteur intérieure
xiao_slot = xiao_w + 0.6;
corner_gap = 2.0;                   // le XIAO ne peut pas aller dans l'angle arrondi
div_w = 6;                          // travée centrale : LED et vis
bat_slot = battery_l + 0.5;
end_gap = 1.6;

in_l = corner_gap + xiao_slot + rib + div_w + bat_slot + end_gap;
in_w = battery_w + 3;               // 3 mm de couloir pour les fils et l'antenne
out_l = in_l + 2 * wall;
out_w = in_w + 2 * wall;
r_out = r_in + wall;
z_top = face + in_h;                // dessus des parois = dessous du couvercle

x0 = -in_l / 2;
xiao_x0 = x0 + corner_gap;
xiao_cx = xiao_x0 + xiao_slot / 2;
xiao_y0 = -in_w / 2 + 0.2;          // bord du XIAO côté prise USB
xiao_cy = xiao_y0 + xiao_l / 2;
div_x0 = xiao_x0 + xiao_slot + rib;
div_cx = div_x0 + div_w / 2;
bat_cx = div_x0 + div_w + bat_slot / 2;
bat_rib_h = in_h - lip_h - battery_t;   // la batterie repose sur deux nervures

led_y = 4.5;                        // les deux LED : rouge en haut (+Y), verte en bas
boss_y = in_w / 2 - 2.6;
pad_pos = [bat_cx - 6, -2.5];       // centre de la pastille tactile
motor_pos = [bat_cx + 8.5, -2.5];
magnet_pos = [[xiao_cx, 0], [bat_cx + 2, 0]];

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

// ---------------------------------------------------------------------------
// Coque avant
// ---------------------------------------------------------------------------

// Tout ce qui est ajouté à l'intérieur de la coque. Chaque ajout mord de
// « sink » dans le fond et dans les parois : la coque reste d'un seul tenant.
module tray_inner_features() {
    translate([0, 0, face - sink]) {
        // Cale du XIAO côté extrémité, avec sa marche d'appui.
        translate([x0 - sink, xiao_y0 + 3, 0]) cube([corner_gap + sink, xiao_l - 6, rib_h + sink]);
        translate([xiao_x0, xiao_y0 + 3, 0]) cube([1, xiao_l - 6, standoff + sink]);

        // Nervure entre le XIAO et la travée centrale, avec sa marche d'appui.
        translate([xiao_x0 + xiao_slot, -in_w / 2 - sink, 0]) cube([rib, xiao_l + 1.7 + sink, rib_h + sink]);
        translate([xiao_x0 + xiao_slot - 1, xiao_y0 + 3, 0]) cube([1, xiao_l - 6, standoff + sink]);

        // Butées derrière le XIAO : elles encaissent l'effort quand on branche l'USB.
        stop_y = xiao_y0 + xiao_l + 0.3;
        translate([x0 - sink, stop_y, 0]) cube([corner_gap + 1.5 + sink, 1.5, rib_h + 2 + sink]);
        translate([xiao_x0 + xiao_slot - 1.5, stop_y, 0]) cube([1.5 + rib, 1.5, rib_h + 2 + sink]);

        // Fourreaux des deux LED : la LED affleure la face avant.
        for (y = [-led_y, led_y])
            translate([div_cx, y, 0]) cylinder(d = led_d + 2.6, h = led_body_h - face + sink);

        // Colonnes de vis, adossées aux parois.
        for (side = [-1, 1]) hull() {
            translate([div_cx, side * boss_y, 0]) cylinder(d = boss_d, h = in_h + sink);
            translate([div_cx - boss_d / 2, side * (in_w / 2 + sink) - (side > 0 ? 1 : 0), 0])
                cube([boss_d, 1, in_h + sink]);
        }

        // Nervures qui portent la batterie (un couloir reste libre côté bas).
        for (dx = [-16, 16])
            translate([bat_cx + dx - 0.8, -in_w / 2 + 3, 0]) cube([1.6, in_w - 3 + sink, bat_rib_h + sink]);

        // Logement de l'interrupteur, contre la paroi du haut.
        for (side = [-1, 1])
            translate([bat_cx + side * (switch_l / 2 + 0.15 + rib / 2) - rib / 2,
                       in_w / 2 - switch_depth, 0])
                cube([rib, switch_depth + sink, switch_h + sink]);

        // Repères de collage : pastille tactile et vibreur.
        translate([pad_pos[0], pad_pos[1], 0]) ring(pad_d + 1.2, 0.6, 0.4 + sink);
        translate([motor_pos[0], motor_pos[1], 0]) ring(motor_d + 1.2, 0.6, 0.4 + sink);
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
    for (y = [-led_y, led_y])
        translate([div_cx, y, -1]) cylinder(d = led_d + 0.3, h = led_body_h + 2);

    // Avant-trous des vis.
    for (side = [-1, 1])
        translate([div_cx, side * boss_y, z_top - 8.5]) cylinder(d = screw_pilot_d, h = 9);

    // Fente du levier de l'interrupteur.
    translate([bat_cx - 2.3, in_w / 2 - 1, face + switch_h / 2 - 1.1]) cube([4.6, wall + 2, 2.2]);

    // Ouïes du micro : cinq fentes en forme d'onde sonore.
    slot_lengths = [3, 6, 9, 6, 3];
    for (i = [0 : 4])
        translate([xiao_cx + (i - 2) * 2.2, xiao_cy, -1]) hull() {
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

            // Lèvre de centrage, interrompue au droit des colonnes de vis.
            difference() {
                translate([0, 0, z_top - lip_h]) linear_extrude(lip_h + eps) difference() {
                    rounded_rect(in_l - 2 * fit, in_w - 2 * fit, r_in - fit);
                    rounded_rect(in_l - 2 * fit - 2 * rib, in_w - 2 * fit - 2 * rib, r_in - fit - rib);
                }
                for (side = [-1, 1])
                    translate([div_cx - boss_d / 2 - 0.5, side * in_w / 2 - (side > 0 ? 6 : 0), z_top - lip_h - 1])
                        cube([boss_d + 1, 6, lip_h + 1]);
                // … et au-dessus du XIAO, qui monte presque jusqu'au couvercle.
                translate([xiao_x0 - 0.5, -in_w / 2 - 1, z_top - lip_h - 1])
                    cube([xiao_slot + 1, 4, lip_h + 1]);
            }
        }

        // Passages des vis et logements des têtes.
        for (side = [-1, 1]) translate([div_cx, side * boss_y, 0]) {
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
    translate([bat_cx - battery_l / 2, in_w / 2 - 0.8 - battery_w, face + bat_rib_h])
        cube([battery_l, battery_w, battery_t]);
    // LED
    for (y = [-led_y, led_y]) {
        translate([div_cx, y, 0]) cylinder(d = led_d, h = led_body_h);
        translate([div_cx, y, led_body_h]) cylinder(d = led_d + 0.8, h = 1);
    }
    // Interrupteur
    translate([bat_cx - switch_l / 2, in_w / 2 - switch_depth, face]) cube([switch_l, switch_depth, switch_h]);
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
    color("LightSteelBlue") translate([0, 0, 14]) lid();
    color("SlateGray") translate([0, 0, 28]) plate();
}
