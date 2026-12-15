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
# Messages of the unstressed length of the CABLE elements (command variable EPSA).

from ..Utilities import _

cata_msg = {
    1: _(
        """
Élément CABLE : la variable de commande EPSAXX vaut %(r1)g. La longueur à vide
l0 (1 + EPSAXX) doit être strictement positive.
"""
    ),
    2: _(
        """
Élément %(k1)s : la variable de commande EPSA (longueur à vide) vaut EPSAXX = %(r1)g.
Seuls les éléments CABLE la prennent en compte. Affectez EPSA (AFFE_VARC) aux seules
mailles de câbles.
"""
    ),
}
