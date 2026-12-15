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
# Messages of CALC_COMB_NL.

from ..Utilities import _

cata_msg = {
    1: _(
        """
La table TABLE_COEF n'a pas de colonne NOM_COMB : elle doit être produite par
CALC_COMB_EUROCODE avec FORMAT='POST_COMBINAISON' (une colonne par cas).
"""
    ),
    2: _(
        """
La combinaison %(k1)s demandée sous NOM_COMB n'est pas dans la table TABLE_COEF.
"""
    ),
    3: _(
        """
Le cas %(k1)s est donné deux fois sous AFFE.
"""
    ),
    4: _(
        """
Le cas %(k1)s a un coefficient non nul dans la combinaison %(k2)s, mais aucune
charge ne lui est affectée sous AFFE.
"""
    ),
    5: _(
        """
Combinaison %(k1)s calculée en non linéaire.
"""
    ),
    6: _(
        """
La combinaison %(k1)s compte %(i1)d cas variables de CAS_VARIABLE : les %(i2)d
sous-ensembles de cas retirés dépassent la limite de 64 calculs par combinaison.
Réduire CAS_VARIABLE ou séparer les combinaisons.
"""
    ),
    7: _(
        """
Le cas %(k1)s donné sous %(k2)s n'est pas une colonne de la table TABLE_COEF.
"""
    ),
    8: _(
        """
La durée de l'application des combinaisons (ETAT/DUREE = %(r1)g) doit être
strictement positive.
"""
    ),
}
