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


def calc_surf_infl_prod(EFFET=None, **args):
    if args.get("__all__"):
        return (evol_elas, table_sdaster)
    if EFFET:
        return table_sdaster
    return evol_elas


CALC_SURF_INFL = OPER(
    nom="CALC_SURF_INFL",
    op=198,
    sd_prod=calc_surf_infl_prod,
    fr=tr(
        "Surfaces d'influence : déplacements et réactions pour une force unitaire "
        "posée successivement sur chaque noeud d'une grille du tablier"
    ),
    reentrant="n",
    MATR_RIGI=SIMP(statut="o", typ=matr_asse_depl_r),
    CHAM_MATER=SIMP(statut="f", typ=cham_mater),
    CARA_ELEM=SIMP(statut="f", typ=cara_elem),
    GROUP_NO=SIMP(statut="o", typ=grno),
    DIRECTION=SIMP(statut="f", typ="R", min=3, max=3, defaut=(0.0, 0.0, -1.0)),
    # influence surfaces of given effects by the adjoint solution (one solution
    # per effect): a table INST (rank), ABSC, COOR_X, COOR_Y, COOR_Z + one
    # column per effect; CHAM_MATER and CARA_ELEM required
    EFFET=FACT(
        statut="f",
        max="**",
        NOM=SIMP(statut="o", typ="TXM", validators=LongStr(1, 16)),
        NOM_CHAM=SIMP(
            statut="o",
            typ="TXM",
            into=("DEPL", "REAC_NODA", "EFGE", "SIGM", "POINT_CHAUD", "COUPE"),
        ),
        b_noeud=BLOC(
            condition="""is_in("NOM_CHAM", ("DEPL", "REAC_NODA"))""",
            GROUP_NO=SIMP(statut="o", typ=grno),
            NOM_CMP=SIMP(statut="o", typ="TXM", into=("DX", "DY", "DZ", "DRX", "DRY", "DRZ")),
        ),
        b_efge=C_EFFET_COQUE("EFGE"),
        b_sigm=C_EFFET_COQUE("SIGM"),
        b_point=C_EFFET_COQUE("POINT_CHAUD"),
        # resultant at POINT of the forces applied on GROUP_MA, through the
        # nodes GROUP_NO, by the rest of the structure; axes (AXE_X, AXE_Y)
        b_coupe=BLOC(
            condition="""equal_to("NOM_CHAM", 'COUPE')""",
            GROUP_NO=SIMP(statut="o", typ=grno),
            GROUP_MA=SIMP(statut="o", typ=grma),
            POINT=SIMP(statut="o", typ="R", min=3, max=3),
            AXE_X=SIMP(statut="f", typ="R", min=3, max=3, defaut=(1.0, 0.0, 0.0)),
            AXE_Y=SIMP(statut="f", typ="R", min=3, max=3, defaut=(0.0, 1.0, 0.0)),
            NOM_CMP=SIMP(statut="o", typ="TXM", into=("N", "VY", "VZ", "MT", "MFY", "MFZ")),
        ),
    ),
    SOLVEUR=C_SOLVEUR("MECA_STATIQUE"),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
