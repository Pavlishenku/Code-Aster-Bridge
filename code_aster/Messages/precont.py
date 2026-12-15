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

# Messages of CALC_PRECONT_BARRE and CALC_PERTES_PRECONT.

from ..Utilities import _

cata_msg = {
    1: _(
        """
Les abscisses du tracé du câble doivent être strictement croissantes
(%(r1)f puis %(r2)f).
"""
    ),
    2: _(
        """
Le tracé du câble doit commencer à l'abscisse 0 et finir à la longueur du chemin
%(r3)f (premier point %(r1)f, dernier point %(r2)f).
"""
    ),
    3: _(
        """
Au moins un des deux ancrages doit être actif.
"""
    ),
    4: _(
        """
Le recul de l'ancrage %(i1)d s'étend au-delà du point de tension minimale du
câble tendu à ses deux extrémités : ce cas n'est pas traité.
"""
    ),
    5: _(
        """
Le recul de l'ancrage %(i1)d est trop grand : la tension du câble deviendrait
négative ou nulle.
"""
    ),
    6: _(
        """
La table %(k1)s ne contient pas les lignes CABLE d'un câble (au moins deux).
"""
    ),
    7: _(
        """
La table d'efforts %(k1)s ne contient pas de station de part et d'autre de
l'abscisse locale %(r1)f de la maille %(i2)d, numéro d'ordre %(i1)d.
"""
    ),
    8: _(
        """
Les abscisses des lignes CABLE de la table %(k1)s doivent être croissantes et
aller de 0 à la longueur du chemin.
"""
    ),
    9: _(
        """
Le groupe de noeuds %(k1)s doit contenir un seul noeud, extrémité du toron.
"""
    ),
    10: _(
        """
Les mailles du groupe %(k1)s doivent être des SEG2 formant une chaîne qui va
du premier au second noeud de GROUP_NO_ANCRAGE.
"""
    ),
    11: _(
        """
Longueur de transmission retenue : %(r1)f.
"""
    ),
    12: _(
        """
Les longueurs gainées %(r1)f et %(r2)f atteignent la longueur du toron %(r3)f.
"""
    ),
    13: _(
        """
Les charges du câble sur la poutre courbe %(k1)s ne peuvent pas être calculées :
l'intervalle entre deux abscisses du câble est dégénéré.
"""
    ),
}
