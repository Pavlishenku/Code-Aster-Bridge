# --------------------------------------------------------------------
# Copyright (C) 2026 - Anas Hafid
# This file is part of a modified version of code_aster.
#
# code_aster is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# code_aster is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with code_aster.  If not, see <http://www.gnu.org/licenses/>.
# --------------------------------------------------------------------


# Messages of CALC_FORME_CABLE.

from ..Utilities import _

cata_msg = {
    1: _(
        """
POINT_DROIT doit être à droite de POINT_GAUCHE (abscisse x strictement plus grande).
"""
    ),
    2: _(
        """
ABSC_FLECHE doit être strictement comprise entre les abscisses des deux ancrages.
"""
    ),
    3: _(
        """
SUSPENTE : CHARGE doit avoir une seule valeur ou autant de valeurs que ABSC.
"""
    ),
    4: _(
        """
SUSPENTE : les abscisses ABSC doivent être strictement croissantes et strictement
comprises entre celles des deux ancrages.
"""
    ),
    5: _(
        """
SUSPENTE : COTE_PIED doit avoir autant de valeurs que ABSC, et RIGI_AXIALE doit
être renseignée avec COTE_PIED ou POINT_PIED.
"""
    ),
    6: _(
        """
La forme du câble ne peut pas être calculée : l'itération de Newton n'a pas trouvé
de direction de descente. Vérifiez la flèche ou la tension horizontale demandées.
"""
    ),
    7: _(
        """
La recherche de forme n'a pas convergé en %(i1)d itérations (résidu %(r1)g m).
"""
    ),
    8: _(
        """
Suspente %(i1)d : le pied est au-dessus du point d'attache sur le câble.
"""
    ),
    9: _(
        """
La flèche demandée doit être positive et compatible avec des suspentes tendues
(moment isostatique positif), et TENSION_H doit être strictement positive.
"""
    ),
    10: _(
        """
RETENUE : l'ancrage d'un câble de retenue doit être à l'extérieur de la travée
(à gauche de POINT_GAUCHE pour COTE='GAUCHE', à droite de POINT_DROIT pour COTE='DROIT').
"""
    ),
    11: _(
        """
SUSPENTE : POINT_PIED doit donner %(i1)d coordonnées par suspente (autant de points que
de valeurs de ABSC).
"""
    ),
    12: _(
        """
Les points POINT_GAUCHE, POINT_DROIT et POINT_ANCRAGE doivent avoir le même nombre de
coordonnées : (x, z) pour un câble plan, (x, y, z) pour un câble spatial.
"""
    ),
    13: _(
        """
Le poids propre des suspentes (POIDS_LINEIQUE de SUSPENTE) demande leur pied
(COTE_PIED ou POINT_PIED) et leur rigidité axiale (RIGI_AXIALE).
"""
    ),
    14: _(
        """
RETENUE : une selle FIXE demande FLECHE (avec ABSC_FLECHE) ou TENSION_H ; une selle
GLISSANTE n'en accepte aucun, la tension à la selle étant celle du câble porteur.
"""
    ),
    15: _(
        """
RETENUE : les abscisses ABSC des suspentes et ABSC_FLECHE doivent être strictement
comprises entre l'ancrage et la selle, et ABSC strictement croissantes.
"""
    ),
    16: _(
        """
RETENUE : COTE_PIED demande la rigidité axiale des suspentes, donnée par RIGI_AXIALE
du mot-clé facteur SUSPENTE (avec COTE_PIED ou POINT_PIED).
"""
    ),
    17: _(
        """
SOUPLESSE_PYLONE doit avoir %(i1)d valeurs, comme les points du câble.
"""
    ),
}
