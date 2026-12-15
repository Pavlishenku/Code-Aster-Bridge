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


from ..Commons import *
from ..Language.DataStructure import *
from ..Language.Syntax import *


def calc_modes_cable_prod(self, MATR_RIGI=None, MATR_MASS=None, **args):
    if args.get("__all__"):
        return mode_meca
    if MATR_RIGI is not None:
        self.type_sdprod(MATR_RIGI, matr_asse_depl_r)
    if MATR_MASS is not None:
        self.type_sdprod(MATR_MASS, matr_asse_depl_r)
    return mode_meca


CALC_MODES_CABLE = MACRO(
    nom="CALC_MODES_CABLE",
    op=OPS("code_aster.MacroCommands.calc_modes_cable_ops.calc_modes_cable_ops"),
    sd_prod=calc_modes_cable_prod,
    fr=tr(
        "Modes propres autour d'un état d'équilibre non linéaire (structures à "
        "câbles) : matrice tangente, masse et extraction des modes"
    ),
    reentrant="n",
    RESULTAT=SIMP(statut="o", typ=evol_noli),
    regles=(EXCLUS("INST", "NUME_ORDRE"),),
    INST=SIMP(statut="f", typ="R"),
    NUME_ORDRE=SIMP(statut="f", typ="I"),
    CHAR_CINE=SIMP(statut="o", typ=char_cine_meca, validators=NoRepeat(), max="**"),
    # elements whose elastic stiffness RIGI_MECA is added (beams, bars,
    # shells; not CABLE elements, whose RIGI_GEOM is the full tangent)
    GROUP_MA_RIGI=SIMP(statut="f", typ=grma, validators=NoRepeat(), max="**"),
    # elements whose RIGI_GEOM is added (CABLE elements, beams; whole model
    # by default)
    GROUP_MA_GEOM=SIMP(statut="f", typ=grma, validators=NoRepeat(), max="**"),
    OPTION=SIMP(statut="f", typ="TXM", defaut="PLUS_PETITE", into=("PLUS_PETITE", "BANDE")),
    b_petite=BLOC(
        condition="""equal_to("OPTION", 'PLUS_PETITE')""",
        NMAX_FREQ=SIMP(statut="f", typ="I", defaut=10, val_min=1),
    ),
    b_bande=BLOC(
        condition="""equal_to("OPTION", 'BANDE')""",
        FREQ=SIMP(
            statut="o", typ="R", min=2, max=2, validators=AndVal((OrdList("croissant"), NoRepeat()))
        ),
    ),
    METHODE=SIMP(
        statut="f", typ="TXM", defaut="SORENSEN", into=("SORENSEN", "JACOBI", "TRI_DIAG", "QZ")
    ),
    # assembled tangent stiffness and mass (optional outputs)
    MATR_RIGI=SIMP(statut="f", typ=CO),
    MATR_MASS=SIMP(statut="f", typ=CO),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
