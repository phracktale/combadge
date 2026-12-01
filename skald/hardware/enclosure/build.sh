#!/usr/bin/env bash
# Régénère tout ce qui découle de skald_badge.scad :
#   - les cinq pièces à imprimer (stl/) ;
#   - les cotes d'assemblage de la visionneuse 3D (viewer/poses.json).
#
# À relancer après chaque modification du modèle :   ./build.sh
set -euo pipefail
cd "$(dirname "$0")"

for piece in tray lid core plate bail; do
    echo "Pièce : $piece"
    openscad -D "part=\"$piece\"" -o "stl/skald_$piece.stl" skald_badge.scad
done

# La visionneuse doit savoir où poser chaque pièce. OpenSCAD affiche ces cotes
# sous la forme « ECHO: closed_z = 14.6, core = [37, 51.5, 0.8], … » ; il
# suffit de mettre les noms entre guillemets pour obtenir du JSON.
echo "Cotes de la visionneuse"
poses_echo="$(mktemp --suffix=.echo)"
openscad -D 'part="poses"' -o "$poses_echo" skald_badge.scad
{
    echo "{"
    sed -n 's/^ECHO: //p' "$poses_echo" | sed -E 's/([a-z_]+) = /"\1": /g'
    echo "}"
} > viewer/poses.json
rm -f "$poses_echo"

echo "Terminé. Pour voir le résultat : python3 -m http.server 8000, puis http://localhost:8000/viewer/"
