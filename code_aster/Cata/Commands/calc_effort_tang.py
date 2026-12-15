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

CALC_EFFORT_TANG = OPER(
    nom="CALC_EFFORT_TANG",
    op=96,
    sd_prod=evol_noli,
    fr=tr(
        "Accroissements des efforts internes associés à des accroissements de "
        "déplacement autour d'un état d'équilibre non linéaire (lignes et surfaces "
        "d'influence sur la rigidité tangente)"
    ),
    reentrant="n",
    # equilibrium state about which the increments are taken
    ETAT=FACT(
        statut="o",
        max=1,
        RESULTAT=SIMP(statut="o", typ=evol_noli),
        regles=(EXCLUS("INST", "NUME_ORDRE"),),
        INST=SIMP(statut="f", typ="R"),
        NUME_ORDRE=SIMP(statut="f", typ="I"),
    ),
    COMPORTEMENT=C_COMPORTEMENT("MECA_NON_LINE"),
    # displacement increments, e.g. the influence lines of CALC_LIGNE_INFL or
    # CALC_SURF_INFL computed with the matrix of CALC_MATR_TANG
    RESULTAT=SIMP(statut="o", typ=evol_elas),
    # step of the central difference, relative to the size of the mesh
    PAS_RELATIF=SIMP(statut="f", typ="R", defaut=1.0e-5, val_min=0.0),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
