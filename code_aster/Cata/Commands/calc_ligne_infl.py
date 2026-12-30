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


def calc_ligne_infl_prod(EFFET=None, **args):
    if args.get("__all__"):
        return (evol_elas, table_sdaster)
    if EFFET:
        return table_sdaster
    return evol_elas


CALC_LIGNE_INFL = OPER(
    nom="CALC_LIGNE_INFL",
    op=198,
    sd_prod=calc_ligne_infl_prod,
    fr=tr(
        "Lignes d'influence : déplacements et réactions pour une force unitaire "
        "parcourant les noeuds ordonnés d'un chemin de roulement"
    ),
    reentrant="n",
    MATR_RIGI=SIMP(statut="o", typ=matr_asse_depl_r),
    CHAM_MATER=SIMP(statut="f", typ=cham_mater),
    CARA_ELEM=SIMP(statut="f", typ=cara_elem),
    GROUP_NO=SIMP(statut="o", typ=grno),
    DIRECTION=SIMP(statut="f", typ="R", min=3, max=3, defaut=(0.0, 0.0, -1.0)),
    # influence lines of given effects by the Muller-Breslau principle (one
    # solution per effect, exact between the nodes): a table ABSC + one column
    # per effect; CHAM_MATER and CARA_ELEM required
    EFFET=FACT(
        statut="f",
        max="**",
        NOM=SIMP(statut="o", typ="TXM", validators=LongStr(1, 16)),
        NOM_CHAM=SIMP(statut="o", typ="TXM", into=("DEPL", "REAC_NODA", "EFGE")),
        b_noeud=BLOC(
            condition="""is_in("NOM_CHAM", ("DEPL", "REAC_NODA"))""",
            GROUP_NO=SIMP(statut="o", typ=grno),
            NOM_CMP=SIMP(statut="o", typ="TXM", into=("DX", "DY", "DZ", "DRX", "DRY", "DRZ")),
        ),
        b_efge=BLOC(
            condition="""equal_to("NOM_CHAM", 'EFGE')""",
            regles=(UN_PARMI("GROUP_NO", "ABSC"),),
            # one beam cell; the section: one of its nodes, or its local abscissa
            GROUP_MA=SIMP(statut="o", typ=grma),
            GROUP_NO=SIMP(statut="f", typ=grno),
            ABSC=SIMP(statut="f", typ="R", val_min=0.0),
            NOM_CMP=SIMP(statut="o", typ="TXM", into=("N", "VY", "VZ", "MT", "MFY", "MFZ")),
        ),
    ),
    # moving load of the lines of EFFET: the unit force, or a unit temperature
    # (gradient along the local axis y or z of the beams) per unit length
    CHARGE=SIMP(statut="f", typ="TXM", defaut="FORCE", into=("FORCE", "TEMP", "GRAD_Y", "GRAD_Z")),
    # points per beam of the path in the table (EFFET)
    NB_POINT=SIMP(statut="f", typ="I", defaut=10, val_min=1),
    SOLVEUR=C_SOLVEUR("MECA_STATIQUE"),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
