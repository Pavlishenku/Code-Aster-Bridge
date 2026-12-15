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

# Messages of CALC_MATR_TANG and CALC_EFFORT_TANG.

from ..Utilities import _

cata_msg = {
    1: _(
        """
L'intégration du comportement a échoué à l'état d'équilibre demandé : la matrice
tangente ou les efforts internes ne peuvent pas être calculés. Vérifiez que
COMPORTEMENT est celui du calcul non linéaire qui a produit l'état.
"""
    ),
    2: _(
        """
Le résultat ne contient pas de champ de déplacement à l'état demandé.
"""
    ),
    3: _(
        """
Le résultat ne contient pas d'état à l'instant %(r1)f.
"""
    ),
    4: _(
        """
Le résultat ne porte pas de champ de matériau à l'état demandé.
"""
    ),
    5: _(
        """
Le résultat ne contient pas le champ %(k1)s à l'état demandé : l'état doit avoir
été calculé par STAT_NON_LINE.
"""
    ),
    6: _(
        """
Le champ d'accroissement de déplacement de numéro d'ordre %(i1)d est absent.
"""
    ),
    7: _(
        """
L'élément de plaque %(k1)s est calculé en GROT_GDEP : sa matrice tangente, écrite dans le
repère actualisé de l'élément, ne contient pas la rigidité géométrique (les efforts de
membrane ne raidissent pas la flexion). Les lignes et surfaces d'influence calculées avec
elle seraient celles de la plaque sans ses efforts de membrane.

Conseil : modélisez les coques par COQUE_3D, dont la matrice tangente en GROT_GDEP est
complète.
"""
    ),
    8: _(
        """
Un noeud d'une coque COQUE_3D calculée en GROT_GDEP appartient aussi à un élément
%(k1)s. Ces coques lisent la rotation totale de leurs noeuds dans le champ
d'accroissement, que l'élément %(k1)s lirait comme un accroissement : la matrice
tangente et les efforts linéarisés ne peuvent pas être calculés pour les deux à la fois.

Conseil : reliez les coques aux autres éléments par une liaison (LIAISON_SOLIDE,
LIAISON_ELEM) entre des noeuds distincts.
"""
    ),
}
