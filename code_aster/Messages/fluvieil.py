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

from ..Utilities import _

cata_msg = {
    1: _(
        """
BETON_FLUA_VIEIL : le chaînon de Kelvin %(i1)d doit avoir à la fois TAUX_%(i1)d et J%(i1)d, et les
chaînons doivent être numérotés à partir de 1 sans lacune.
"""
    ),
    2: _(
        """
BETON_FLUA_VIEIL : le temps de retard TAUX_%(i1)d doit être strictement positif.
"""
    ),
    3: _(
        """
La relation BETON_FLUA_VIEIL n'est intégrée que dans les fibres des poutres multifibres
(DEFI_COMPOR / MULTIFIBRE) ; elle n'est pas disponible pour la modélisation %(k1)s.
"""
    ),
}
