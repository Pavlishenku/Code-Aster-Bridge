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

CALC_CHAINE_KELVIN = OPER(
    nom="CALC_CHAINE_KELVIN",
    op=74,
    sd_prod=table_sdaster,
    fr=tr(
        "Ajustement d'une fonction de fluage par une chaîne de Kelvin vieillissante, aux moindres "
        "carrés relatifs : C(t, t0) = A(t0) somme J_i (1 - exp(-(t - t0)/tau_i)), ou une amplitude "
        "J_i(t0) propre à chaque chaînon"
    ),
    reentrant="n",
    TABLE=SIMP(
        statut="o",
        typ=table_sdaster,
        fr=tr("Table de CALC_LOI_DIFFEREE (colonnes AGE_CHARG, AGE, PHI et E_REF)"),
    ),
    TAU=SIMP(
        statut="f",
        typ="R",
        max="**",
        val_min=0.0,
        fr=tr(
            "Temps de retard, en jours ; défaut : les demi-décades d'une décade sous la plus courte "
            "durée de la table à une décade au-delà de la plus longue"
        ),
    ),
    AMPLITUDE=SIMP(
        statut="f",
        typ="TXM",
        defaut="UNIQUE",
        into=("UNIQUE", "CHAINON"),
        fr=tr(
            "UNIQUE : une amplitude A(t0) commune aux chaînons (lois de forme produit) ; "
            "CHAINON : une amplitude J_i(t0) par chaînon et par âge de chargement"
        ),
    ),
    b_chainon=BLOC(
        condition="""equal_to("AMPLITUDE", 'CHAINON')""",
        LISSAGE=SIMP(
            statut="f",
            typ="R",
            defaut=1.0e-3,
            val_min=0.0,
            fr=tr(
                "Poids des différences secondes du spectre J_i, rapportées à la plus grande "
                "souplesse de l'âge ; 0 : moindres carrés positifs seuls"
            ),
        ),
    ),
    PRECISION=SIMP(
        statut="f",
        typ="R",
        defaut=0.05,
        val_min=0.0,
        fr=tr("Écart relatif maximal au-delà duquel une alarme est émise"),
    ),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
