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

CALC_RAFALE = OPER(
    nom="CALC_RAFALE",
    op=62,
    sd_prod=table_sdaster,
    fr=tr(
        "Réponse d'un tablier de pont à la turbulence du vent (rafales) sur base modale : "
        "écarts-types de fond et résonant, facteur de pointe de l'EN 1991-1-4"
    ),
    reentrant="n",
    regles=(
        UN_PARMI("VB_0", "REGION"),
        EXCLUS("C_PROB", "PERIODE_RETOUR"),
        UN_PARMI("CATEGORIE_TERRAIN", "Z0"),
        ENSEMBLE("Z0", "Z_MIN"),
    ),
    MODE_MECA=SIMP(statut="o", typ=mode_meca),
    NUME_ORDRE=SIMP(statut="f", typ="I", max="**", validators=NoRepeat()),
    AMOR_REDUIT=SIMP(statut="o", typ="R", max="**", val_min=0.0),
    GROUP_MA=SIMP(statut="o", typ=grma, max="**", fr=tr("Mailles segments du tablier")),
    # site, as in CALC_VENT
    ANNEXE=SIMP(statut="f", typ="TXM", defaut="FR", into=("FR", "EN")),
    VB_0=SIMP(statut="f", typ="R", val_min=0.0),
    REGION=SIMP(
        statut="f",
        typ="TXM",
        into=("1", "2", "3", "4", "GUADELOUPE", "MARTINIQUE", "REUNION", "GUYANE"),
    ),
    C_DIR=SIMP(statut="f", typ="R", defaut=1.0),
    C_SEASON=SIMP(statut="f", typ="R", defaut=1.0),
    C_PROB=SIMP(statut="f", typ="R"),
    PERIODE_RETOUR=SIMP(statut="f", typ="R"),
    CATEGORIE_TERRAIN=SIMP(
        statut="f", typ="TXM", into=("0", "I", "II", "III", "IIIA", "IIIB", "IV")
    ),
    Z0=SIMP(statut="f", typ="R", val_min=0.0),
    Z_MIN=SIMP(statut="f", typ="R", val_min=0.0),
    C_O=SIMP(statut="f", typ="R", defaut=1.0),
    OROGRAPHIE=SIMP(statut="f", typ="TXM", defaut="MARQUEE", into=("MARQUEE", "COMPLEXE")),
    K_I=SIMP(statut="f", typ="R"),
    RHO=SIMP(statut="f", typ="R"),
    # turbulence
    DIRECTION=SIMP(
        statut="f", typ="R", min=2, max=2, fr=tr("Direction horizontale du vent (X, Y)")
    ),
    SPECTRE=SIMP(statut="f", typ="TXM", defaut="EN", into=("EN", "VON_KARMAN")),
    RAPP_I_W=SIMP(statut="f", typ="R", defaut=0.5, fr=tr("Rapport I_w / I_u")),
    RAPP_L_W=SIMP(statut="f", typ="R", defaut=1.0 / 12.0, fr=tr("Rapport L_w / L_u")),
    C_UY=SIMP(statut="f", typ="R", defaut=10.0),
    C_UZ=SIMP(statut="f", typ="R", defaut=10.0),
    C_WY=SIMP(statut="f", typ="R", defaut=3.0),
    C_WZ=SIMP(statut="f", typ="R", defaut=3.0),
    # aerodynamics of the deck
    LARGEUR=SIMP(statut="o", typ="R", val_min=0.0),
    C_D=SIMP(statut="o", typ="R"),
    C_L=SIMP(statut="f", typ="R", defaut=0.0),
    C_M=SIMP(statut="f", typ="R", defaut=0.0),
    DC_D=SIMP(statut="f", typ="R", defaut=0.0, fr=tr("dC_D / d alpha (par radian)")),
    DC_L=SIMP(statut="f", typ="R", defaut=0.0, fr=tr("dC_L / d alpha (par radian)")),
    DC_M=SIMP(statut="f", typ="R", defaut=0.0, fr=tr("dC_M / d alpha (par radian)")),
    ADMITTANCE=SIMP(
        statut="f", typ="TXM", defaut="QUASI_STATIQUE", into=("QUASI_STATIQUE", "SEARS", "LIEPMANN")
    ),
    AEROELASTIQUE=SIMP(statut="f", typ="TXM", defaut="NON", into=("OUI", "NON")),
    # response
    OBSERVATION=FACT(
        statut="o",
        max="**",
        regles=(UN_PARMI("GROUP_NO", "NOEUD"),),
        NOM_CHAM=SIMP(
            statut="f", typ="TXM", defaut="DEPL", into=("DEPL", "EFGE_ELNO", "SIEF_ELNO")
        ),
        GROUP_NO=SIMP(statut="f", typ=grno, max="**"),
        NOEUD=SIMP(statut="c", typ=no, max="**"),
        b_depl=BLOC(
            condition="""equal_to("NOM_CHAM", "DEPL")""",
            NOM_CMP=SIMP(
                statut="o",
                typ="TXM",
                max=6,
                validators=NoRepeat(),
                into=("DX", "DY", "DZ", "DRX", "DRY", "DRZ"),
            ),
        ),
        b_elno=BLOC(
            condition="""not equal_to("NOM_CHAM", "DEPL")""",
            GROUP_MA=SIMP(
                statut="o", typ=grma, max="**", fr=tr("Mailles portant les valeurs observées")
            ),
            NOM_CMP=SIMP(statut="o", typ="TXM", max="**", validators=NoRepeat()),
        ),
    ),
    DUREE=SIMP(statut="f", typ="R", defaut=600.0, fr=tr("Durée de référence du pic")),
    NB_FREQ=SIMP(statut="f", typ="I", defaut=200, val_min=10),
    NB_FREQ_MODE=SIMP(statut="f", typ="I", defaut=40, val_min=0),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
