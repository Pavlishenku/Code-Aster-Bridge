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
# Messages of CALC_CHAINE_KELVIN.

from ..Utilities import _

cata_msg = {
    1: _(
        """
La colonne %(k1)s de la table n'a pas autant de valeurs que la colonne AGE_CHARG : chaque ligne
doit renseigner AGE_CHARG, AGE, PHI et E_REF.
"""
    ),
    2: _(
        """
La table ne contient aucun point de durée t - t0 positive et de fluage PHI / E_REF positif.
"""
    ),
    3: _(
        """
La table ne fournit que %(i1)d points de fluage pour %(i2)d temps de retard : réduisez TAU ou
ajoutez des âges.
"""
    ),
    4: _(
        """
La chaîne de Kelvin s'écarte de la fonction de fluage de %(r1)f en valeur relative, au-delà de
PRECISION = %(r2)f. Ajoutez des temps de retard (TAU) sur l'intervalle des durées.
"""
    ),
    5: _(
        """
À l'âge de chargement %(r1)f, la table ne fournit que %(i1)d points de fluage pour %(i2)d temps de
retard : réduisez TAU ou ajoutez des durées à cet âge.
"""
    ),
}
