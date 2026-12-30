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

from cataelem.Tools.base_objects import Option
import cataelem.Commons.parameters as SP


RIGI_MECA_SF1D1D = Option(
    para_in=(
        SP.PCACABL,
        SP.PCOEFDY,
        SP.PCOEFFR,
        SP.PDEPLMR,
        SP.PDEPLPR,
        SP.PFF1D1D,
        SP.PINSTR,
        SP.PGEOMER,
        SP.PMATERC,
        SP.PVITPLU,
        SP.PACCPLU,
    ),
    para_out=(SP.PMATUNS,),
    condition=(),
    comment=""" RIGI_MECA_SF1D1D (MOT-CLE : FORCE_POUTRE, TYPE_CHARGE='SUIV'): MATRICE
           TANGENTE ELEMENTAIRE D'UNE FORCE LINEIQUE SUIVEUSE DONNEE PAR DES
           FONCTIONS (CABLE_CATENAIRE, CABLE) : POSITION, CORDE, VITESSE ET
           ACCELERATION COURANTES""",
)
