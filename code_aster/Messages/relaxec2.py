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
# Messages of the behaviour BETON_FLUA_VIEIL.
# Messages of the behaviour RELAX_EC2.

from ..Utilities import _

cata_msg = {
    1: _(
        """
La relation RELAX_EC2 n'est intégrée que dans les éléments de barre (modélisation BARRE) ;
elle n'est pas disponible pour la modélisation %(k1)s.
"""
    ),
    2: _(
        """
RELAX_EC2 : la classe de relaxation doit valoir 1, 2 ou 3 et F_PRG doit être strictement
positive.
"""
    ),
}
