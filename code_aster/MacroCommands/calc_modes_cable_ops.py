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


"""CALC_MODES_CABLE: vibration modes about a nonlinear equilibrium state.

The tangent stiffness at the state (SIEF_ELGA, DEPL of the result) is
RIGI_MECA on GROUP_MA_RIGI + RIGI_GEOM on GROUP_MA_GEOM (whole model by
default); an element type lacking an option stops code_aster, hence the
explicit groups:

- CABLE elements have no RIGI_MECA; their RIGI_GEOM with the displacement
  is the full tangent (elastic stiffness in the deformed configuration plus
  the geometric stiffness of the tension);
- beams add their elastic stiffness and their geometric stiffness under the
  axial force (initial geometry);
- bars add their elastic stiffness only.

The modes are then extracted by CALC_MODES (Sorensen, subspace iteration
JACOBI, Lanczos TRI_DIAG or QZ).
"""

from ..Cata.Syntax import _F
from ..CodeCommands import ASSE_MATRICE, CALC_MATR_ELEM, CALC_MODES, CREA_CHAMP, NUME_DDL
from ..Messages import UTMESS


def calc_modes_cable_ops(self, **args):
    """Execute the command."""
    resu = args["RESULTAT"]
    if args.get("INST") is not None:
        where = dict(INST=args["INST"])
    else:
        index = args.get("NUME_ORDRE")
        if index is None:
            index = resu.getLastIndex()
        where = dict(NUME_ORDRE=index)
    model = resu.getModel()
    common = dict(MODELE=model, CHAM_MATER=resu.getMaterialField())
    cara = resu.getElementaryCharacteristics()
    if cara is not None:
        common["CARA_ELEM"] = cara

    sief = CREA_CHAMP(
        TYPE_CHAM="ELGA_SIEF_R", OPERATION="EXTR", NOM_CHAM="SIEF_ELGA", RESULTAT=resu, **where
    )
    depl = CREA_CHAMP(
        TYPE_CHAM="NOEU_DEPL_R", OPERATION="EXTR", NOM_CHAM="DEPL", RESULTAT=resu, **where
    )
    geom = dict(common)
    if args.get("GROUP_MA_GEOM") is not None:
        geom["GROUP_MA"] = args["GROUP_MA_GEOM"]
    kels = [CALC_MATR_ELEM(OPTION="RIGI_GEOM", SIEF_ELGA=sief, DEPL=depl, **geom)]
    if args.get("GROUP_MA_RIGI") is not None:
        kels.insert(0, CALC_MATR_ELEM(OPTION="RIGI_MECA", GROUP_MA=args["GROUP_MA_RIGI"], **common))
    else:
        UTMESS("I", "MODESCABLE_1")
    mel = CALC_MATR_ELEM(OPTION="MASS_MECA", **common)
    numbering = NUME_DDL(MODELE=model)
    kt = ASSE_MATRICE(MATR_ELEM=kels, NUME_DDL=numbering, CHAR_CINE=args["CHAR_CINE"])
    mm = ASSE_MATRICE(MATR_ELEM=mel, NUME_DDL=numbering, CHAR_CINE=args["CHAR_CINE"])
    if args["OPTION"] == "BANDE":
        freq = _F(FREQ=args["FREQ"])
    else:
        freq = _F(NMAX_FREQ=args["NMAX_FREQ"])
    modes = CALC_MODES(
        TYPE_RESU="DYNAMIQUE",
        MATR_RIGI=kt,
        MATR_MASS=mm,
        OPTION=args["OPTION"],
        CALC_FREQ=freq,
        SOLVEUR_MODAL=_F(METHODE=args["METHODE"]),
        INFO=args["INFO"],
    )
    if args.get("MATR_RIGI") is not None:
        self.register_result(kt, args["MATR_RIGI"])
    if args.get("MATR_MASS") is not None:
        self.register_result(mm, args["MATR_MASS"])
    return modes
