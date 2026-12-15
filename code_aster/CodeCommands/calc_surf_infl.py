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

from .calc_ligne_infl import InfluenceLineCalculation


class InfluenceSurfaceCalculation(InfluenceLineCalculation):
    """Command that computes the responses of a structure to a unit force
    standing on each node of a grid over the deck (influence surfaces)."""

    command_name = "CALC_SURF_INFL"


CALC_SURF_INFL = InfluenceSurfaceCalculation.run
