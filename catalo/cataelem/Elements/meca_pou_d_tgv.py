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

# Straight beam with warping and exact non-uniform torsion (Vlasov):
# MECA_POU_D_TG whose torsion-warping stiffness, equivalent loads of span
# torques and torsion state at the Gauss points are those of the exact
# solution of EIw theta'''' - GJ theta'' = m. In the nonlinear options (elastic,
# PETIT or GROT_GDEP) the torsion-warping state is recovered from the generalised
# stresses at the start of the step and incremented exactly; the geometric
# stiffness is that of MECA_POU_D_TG.

import cataelem.Commons.located_components as LC
import cataelem.Commons.parameters as SP
from cataelem.Elements.meca_pou_d_tg import (
    CCAGNPO,
    CCAORIE,
    CFORCEF,
    CFORCER,
    CTEMPSR,
    DDL_MECA,
    MECA_POU_D_TG,
    MVECTUR,
    NGEOMER,
    NVITER,
)
from cataelem.Options.options import OP


class MECA_POU_D_TGV(MECA_POU_D_TG):
    """Straight beam with warping, exact non-uniform torsion (Vlasov)"""

    calculs = (
        # the exact equivalent loads of span torques need E and NU
        OP.CHAR_MECA_FF1D1D(
            te=150,
            para_in=(
                (SP.PCAGNPO, CCAGNPO),
                (OP.CHAR_MECA_FF1D1D.PCAORIE, CCAORIE),
                (SP.PFF1D1D, CFORCEF),
                (SP.PGEOMER, NGEOMER),
                (SP.PINSTR, CTEMPSR),
                (SP.PMATERC, LC.CMATERC),
                (SP.PVARCPR, LC.ZVARCPG),
            ),
            para_out=((SP.PVECTUR, MVECTUR),),
        ),
        OP.CHAR_MECA_FR1D1D(
            te=150,
            para_in=(
                (SP.PCAGNPO, CCAGNPO),
                (OP.CHAR_MECA_FR1D1D.PCAORIE, CCAORIE),
                (SP.PFR1D1D, CFORCER),
                (SP.PGEOMER, NGEOMER),
                (SP.PMATERC, LC.CMATERC),
                (SP.PVARCPR, LC.ZVARCPG),
            ),
            para_out=((SP.PVECTUR, MVECTUR),),
        ),
        OP.CHAR_MECA_SR1D1D(
            te=150,
            para_in=(
                (SP.PCAGNPO, CCAGNPO),
                (OP.CHAR_MECA_SR1D1D.PCAORIE, CCAORIE),
                (SP.PDEPLMR, DDL_MECA),
                (SP.PDEPLPR, DDL_MECA),
                (SP.PGEOMER, NGEOMER),
                (SP.PMATERC, LC.CMATERC),
                (SP.PVARCPR, LC.ZVARCPG),
                (SP.PVENTCX, LC.CVENTCX),
                (SP.PVITER, NVITER),
            ),
            para_out=((SP.PVECTUR, MVECTUR),),
        ),
        # not available: buckling geometric stiffness, rotors, complex loads,
        # fluid coupling, strains and stresses at the nodes
        OP.CHAR_MECA_FC1D1D(te=-1),
        OP.DEGE_ELNO(te=-1),
        OP.MASS_FLUI_STRU(te=-1),
        OP.MECA_GYRO(te=-1),
        OP.RIGI_FLUI_STRU(te=-1),
        OP.RIGI_GEOM(te=-1),
        OP.RIGI_MECA_RO(te=-1),
        OP.SIEF_ELNO(te=-1),
        OP.SIPM_ELNO(te=-1),
        OP.SIPO_ELNO(te=-1),
        OP.VARI_ELNO(te=-1),
    )
