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


# Messages of CALC_CONTRE_FLECHE.

from ..Utilities import _

cata_msg = {
    1: _(
        """
DIRECTION : la direction de la contre-flèche est nulle.
"""
    ),
    2: _(
        """
Le groupe de noeuds %(k1)s n'existe pas dans le maillage %(k2)s du résultat.
"""
    ),
    3: _(
        """
Le maillage cible %(k1)s a %(i1)d noeuds et le maillage %(k2)s du résultat en a %(i2)d :
la géométrie cible doit être définie sur les mêmes noeuds.
"""
    ),
    4: _(
        """
Le champ DEPL du résultat %(k1)s n'existe pas au numéro d'ordre %(i1)d.
"""
    ),
    5: _(
        """
Contre-flèche : %(i1)d noeuds corrigés ; écart maximal entre la position déformée et
la cible : %(r1)g (noeud %(k1)s).
"""
    ),
}
