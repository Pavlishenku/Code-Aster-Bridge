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

CALC_PERTES_PRECONT = OPER(
    nom="CALC_PERTES_PRECONT",
    op=84,
    sd_prod=table_sdaster,
    fr=tr(
        "Pertes de précontrainte d'un câble de CALC_PRECONT_BARRE : raccourcissement "
        "élastique du béton et pertes différées de l'EN 1992-1-1"
    ),
    reentrant="n",
    regles=(AU_MOINS_UN("PERTE_ELAS", "PERTE_DIFF"),),
    MODELE=SIMP(statut="o", typ=modele_sdaster),
    CARA_ELEM=SIMP(statut="o", typ=cara_elem),
    CHAM_MATER=SIMP(statut="o", typ=cham_mater),
    # path of the tendon and its table (CALC_PRECONT_BARRE)
    GROUP_NO=SIMP(statut="o", typ=grno),
    TABLE=SIMP(statut="o", typ=table_sdaster),
    AIRE_CABLE=SIMP(statut="o", typ="R", val_min=0.0),
    MODULE_CABLE=SIMP(statut="o", typ="R", val_min=0.0),
    # elastic shortening (EN 1992-1-1 5.10.5.1): tendons tensioned one after
    # the other, internal forces at tensioning (POST_BARRE)
    PERTE_ELAS=FACT(
        statut="f",
        TABLE=SIMP(statut="o", typ=table_sdaster),
        NUME_ORDRE=SIMP(statut="f", typ="I", defaut=1),
        NB_CABLE=SIMP(statut="o", typ="I", val_min=1),
        E_BETON=SIMP(statut="o", typ="R", val_min=0.0),
    ),
    # time-dependent losses (EN 1992-1-1 5.10.6, expression 5.46),
    # quasi-permanent internal forces (POST_BARRE)
    PERTE_DIFF=FACT(
        statut="f",
        regles=(EXCLUS("DELTA_SIGMA_PR", "CLASSE_RELAX"),),
        TABLE=SIMP(statut="o", typ=table_sdaster),
        NUME_ORDRE=SIMP(statut="f", typ="I", defaut=1),
        E_BETON=SIMP(statut="o", typ="R", val_min=0.0),
        FLUAGE=SIMP(statut="o", typ="R", val_min=0.0),
        RETRAIT=SIMP(statut="o", typ="R"),
        DELTA_SIGMA_PR=SIMP(statut="f", typ="R", val_min=0.0),
        CLASSE_RELAX=SIMP(statut="f", typ="I", into=(1, 2, 3)),
        b_relax=BLOC(
            condition="""exists("CLASSE_RELAX")""",
            RHO_1000=SIMP(statut="o", typ="R", val_min=0.0),
            F_PRG=SIMP(statut="o", typ="R", val_min=0.0),
            DUREE=SIMP(statut="f", typ="R", defaut=500000.0, val_min=0.0),
        ),
    ),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
