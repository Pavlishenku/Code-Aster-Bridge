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

CALC_FLOTTEMENT = OPER(
    nom="CALC_FLOTTEMENT",
    op=64,
    sd_prod=table_sdaster,
    fr=tr(
        "Flottement multimodal d'un tablier de pont (méthode p-k) : branches fréquence et "
        "amortissement en fonction de la vitesse du vent, vitesse critique"
    ),
    reentrant="n",
    MODE_MECA=SIMP(statut="o", typ=mode_meca),
    NUME_ORDRE=SIMP(statut="f", typ="I", max="**", validators=NoRepeat()),
    AMOR_REDUIT=SIMP(statut="o", typ="R", max="**", val_min=0.0),
    GROUP_MA=SIMP(statut="o", typ=grma, max="**", fr=tr("Mailles segments du tablier")),
    DIRECTION=SIMP(statut="f", typ="R", min=2, max=2, fr=tr("Direction horizontale du vent")),
    RHO=SIMP(statut="f", typ="R", defaut=1.25, fr=tr("Masse volumique de l'air")),
    LARGEUR=SIMP(statut="o", typ="R", val_min=0.0),
    MODELE_AERO=SIMP(statut="f", typ="TXM", defaut="THEODORSEN", into=("THEODORSEN", "SCANLAN")),
    b_theodorsen=BLOC(
        condition="""equal_to("MODELE_AERO", 'THEODORSEN')""",
        POSITION_AXE=SIMP(
            statut="f",
            typ="R",
            defaut=0.0,
            fr=tr("Position de l'axe de rotation en demi-largeurs en aval du milieu"),
        ),
    ),
    b_scanlan=BLOC(
        condition="""equal_to("MODELE_AERO", 'SCANLAN')""",
        TABLE_DERIVEES=SIMP(
            statut="o",
            typ=table_sdaster,
            fr=tr("Dérivées de Scanlan : colonnes K, H1 à H4, A1 à A4 (K = B omega / U)"),
        ),
    ),
    VITESSE_MIN=SIMP(statut="o", typ="R"),
    VITESSE_MAX=SIMP(statut="o", typ="R"),
    NB_VITESSE=SIMP(statut="f", typ="I", defaut=60, val_min=1),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
