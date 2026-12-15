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
# Messages of CALC_LOI_DIFFEREE.

from ..Utilities import _

cata_msg = {
    1: _(
        """
Les âges de AGE_CHARGEMENT et de AGE doivent être strictement positifs.
"""
    ),
    2: _(
        """
L'humidité relative %(r1)f %% est inférieure à 40 %% : elle est hors du domaine de validité
des lois de retrait de dessiccation du règlement choisi.
"""
    ),
    3: _(
        """
La résistance fc28 = %(r1)f MPa dépasse 60 MPa : le BPEL 91 ne s'applique pas.
"""
    ),
}
