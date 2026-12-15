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

# Messages of CALC_RAFALE.

from ..Utilities import _

cata_msg = {
    1: _(
        """
La direction du vent doit avoir une composante horizontale non nulle.
"""
    ),
    2: _(
        """
Le résultat %(k1)s ne contient aucun mode.
"""
    ),
    3: _(
        """
AMOR_REDUIT contient %(i1)d valeurs : il en faut une seule ou une par mode (%(i2)d).
"""
    ),
    4: _(
        """
Le mode de numéro d'ordre %(i1)d n'a pas une fréquence et une masse généralisée
strictement positives.
"""
    ),
    5: _(
        """
La maille %(k1)s n'est pas un segment.
"""
    ),
    6: _(
        """
Le système couplé aéroélastique est instable à cette vitesse de vent (amortissement
total négatif ou divergence) : la réponse spectrale n'existe pas.
"""
    ),
    7: _(
        """
La composante %(k1)s n'est pas une composante de déplacement DX à DRZ.
"""
    ),
    8: _(
        """
Aucun des noeuds d'une occurrence de OBSERVATION n'appartient aux mailles de son GROUP_MA.
"""
    ),
    9: _(
        """
Le champ %(k1)s du mode de numéro d'ordre %(i1)d est absent : calculez-le sur MODE_MECA par
CALC_CHAMP avant CALC_RAFALE.
"""
    ),
    10: _(
        """
La composante %(k1)s est absente du champ observé sur la maille %(k2)s.
"""
    ),
}
