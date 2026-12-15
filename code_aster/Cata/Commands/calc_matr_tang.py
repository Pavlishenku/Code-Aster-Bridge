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

CALC_MATR_TANG = OPER(
    nom="CALC_MATR_TANG",
    op=95,
    sd_prod=matr_asse_depl_r,
    fr=tr(
        "Matrice de rigidité tangente cohérente assemblée en un état d'équilibre "
        "d'un calcul non linéaire"
    ),
    reentrant="n",
    RESULTAT=SIMP(statut="o", typ=evol_noli),
    regles=(EXCLUS("INST", "NUME_ORDRE"),),
    INST=SIMP(statut="f", typ="R"),
    NUME_ORDRE=SIMP(statut="f", typ="I"),
    COMPORTEMENT=C_COMPORTEMENT("MECA_NON_LINE"),
    # numbering of the matrix (NUME_DDL with the loads of EXCIT)
    NUME_DDL=SIMP(statut="o", typ=nume_ddl_sdaster),
    # loads whose conditions enter the matrix: dualized (Lagrange multipliers)
    # or eliminated (AFFE_CHAR_CINE)
    EXCIT=FACT(
        statut="f",
        max="**",
        CHARGE=SIMP(statut="o", typ=(char_meca, char_cine_meca)),
        FONC_MULT=SIMP(statut="f", typ=(fonction_sdaster, nappe_sdaster, formule)),
        TYPE_CHARGE=SIMP(statut="f", typ="TXM", defaut="FIXE_CSTE", into=("FIXE_CSTE", "SUIV")),
    ),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
