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

CALC_ENVELOPPE = OPER(
    nom="CALC_ENVELOPPE",
    op=46,
    sd_prod=table_sdaster,
    fr=tr(
        "Enveloppe d'un champ sur des combinaisons de cas de charge, avec les composantes "
        "concomitantes"
    ),
    reentrant="n",
    TABLE_COMB=SIMP(statut="o", typ=table_sdaster, fr=tr("Table de CALC_COMB_EUROCODE")),
    SITUATION=SIMP(
        statut="f",
        typ="TXM",
        into=("ELU_FONDAMENTAL", "ELS_CARACTERISTIQUE", "ELS_FREQUENT", "ELS_QUASI_PERMANENT"),
    ),
    AFFE=FACT(
        statut="o",
        max="**",
        regles=(
            UN_PARMI("RESULTAT", "TABLE"),
            EXCLUS("NUME_ORDRE", "INST"),
            EXCLUS("TABLE", "INST"),
            EXCLUS("NUME_ORDRE_REFE", "INST_REFE"),
            PRESENT_PRESENT("NUME_ORDRE_REFE", "RESULTAT_REFE"),
            PRESENT_PRESENT("INST_REFE", "RESULTAT_REFE"),
            EXCLUS("TABLE", "RESULTAT_REFE"),
        ),
        NOM_CAS=SIMP(statut="o", typ="TXM"),
        RESULTAT=SIMP(statut="f", typ=(evol_elas, evol_noli, mult_elas, evol_char)),
        # e.g. the stations of POST_BARRE; NUME_ORDRE selects the rows of that order
        TABLE=SIMP(statut="f", typ=table_sdaster),
        # default: the last order of RESULTAT
        NUME_ORDRE=SIMP(statut="f", typ="I"),
        INST=SIMP(statut="f", typ="R"),
        # case = field of RESULTAT minus field of RESULTAT_REFE (e.g. the effect of the
        # prestress: analysis with it minus analysis without it); default: last order
        RESULTAT_REFE=SIMP(statut="f", typ=(evol_elas, evol_noli, mult_elas, evol_char)),
        NUME_ORDRE_REFE=SIMP(statut="f", typ="I"),
        INST_REFE=SIMP(statut="f", typ="R"),
    ),
    # cases given by RESULTAT
    NOM_CHAM=SIMP(statut="f", typ="TXM", validators=NoRepeat(), into=C_NOM_CHAM_INTO()),
    # cases given by TABLE: real columns taken as components, columns identifying the rows
    NOM_PARA=SIMP(statut="f", typ="TXM", max="**", validators=NoRepeat()),
    PARA_CLE=SIMP(statut="f", typ="TXM", max="**", validators=NoRepeat()),
    NOM_CMP=SIMP(statut="f", typ="TXM", max="**", validators=NoRepeat()),
    GROUP_MA=SIMP(statut="f", typ=grma, max="**", validators=NoRepeat()),
    GROUP_NO=SIMP(statut="f", typ=grno, max="**", validators=NoRepeat()),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
