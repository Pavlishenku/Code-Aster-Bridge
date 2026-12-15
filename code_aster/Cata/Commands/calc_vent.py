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

CALC_VENT = OPER(
    nom="CALC_VENT",
    op=55,
    sd_prod=table_sdaster,
    fr=tr(
        "Vent statique de l'EN 1991-1-4 et de son annexe nationale française : profil de "
        "pression dynamique de pointe et efforts sur les tabliers de ponts"
    ),
    reentrant="n",
    regles=(
        UN_PARMI("VB_0", "REGION"),
        EXCLUS("C_PROB", "PERIODE_RETOUR"),
        UN_PARMI("CATEGORIE_TERRAIN", "Z0"),
        ENSEMBLE("Z0", "Z_MIN"),
        AU_MOINS_UN("HAUTEUR", "TABLIER"),
    ),
    ANNEXE=SIMP(statut="f", typ="TXM", defaut="FR", into=("FR", "EN")),
    VB_0=SIMP(statut="f", typ="R", val_min=0.0, fr=tr("Valeur de base de la vitesse de référence")),
    REGION=SIMP(
        statut="f",
        typ="TXM",
        into=("1", "2", "3", "4", "GUADELOUPE", "MARTINIQUE", "REUNION", "GUYANE"),
        fr=tr("Région de vent de l'annexe nationale française"),
    ),
    C_DIR=SIMP(statut="f", typ="R", defaut=1.0),
    C_SEASON=SIMP(statut="f", typ="R", defaut=1.0),
    C_PROB=SIMP(statut="f", typ="R"),
    PERIODE_RETOUR=SIMP(statut="f", typ="R", fr=tr("Période de retour en années (> 1)")),
    CATEGORIE_TERRAIN=SIMP(
        statut="f", typ="TXM", into=("0", "I", "II", "III", "IIIA", "IIIB", "IV")
    ),
    Z0=SIMP(statut="f", typ="R", val_min=0.0, fr=tr("Longueur de rugosité")),
    Z_MIN=SIMP(statut="f", typ="R", val_min=0.0, fr=tr("Hauteur minimale")),
    C_O=SIMP(statut="f", typ="R", defaut=1.0, fr=tr("Coefficient d'orographie")),
    OROGRAPHIE=SIMP(
        statut="f",
        typ="TXM",
        defaut="MARQUEE",
        into=("MARQUEE", "COMPLEXE"),
        fr=tr("COMPLEXE : la turbulence croît avec le coefficient d'orographie"),
    ),
    K_I=SIMP(statut="f", typ="R", fr=tr("Coefficient de turbulence")),
    RHO=SIMP(statut="f", typ="R", fr=tr("Masse volumique de l'air")),
    HAUTEUR=SIMP(statut="f", typ="R", max="**", fr=tr("Hauteurs du profil")),
    TABLIER=FACT(
        statut="f",
        max="**",
        NOM_CAS=SIMP(statut="o", typ="TXM"),
        Z_E=SIMP(statut="o", typ="R", fr=tr("Hauteur de référence du tablier")),
        LARGEUR=SIMP(statut="o", typ="R", val_min=0.0),
        D_TOT=SIMP(statut="o", typ="R", val_min=0.0, fr=tr("Hauteur d_tot de la figure 8.3")),
        H_REF=SIMP(
            statut="f", typ="R", val_min=0.0, fr=tr("Hauteur de l'aire de référence par mètre")
        ),
        COURBE=SIMP(statut="f", typ="TXM", defaut="A", into=("A", "B")),
        C_FX0=SIMP(statut="f", typ="R", fr=tr("Coefficient de force imposé")),
        PENTE=SIMP(statut="f", typ="R", defaut=0.0, fr=tr("Dévers transversal (m/m)")),
        ANGL_INCL=SIMP(
            statut="f", typ="R", defaut=0.0, fr=tr("Inclinaison de la face au vent (degrés)")
        ),
        C_SCD=SIMP(statut="f", typ="R", defaut=1.0),
        C_FZ=SIMP(statut="f", typ="R", defaut=0.9),
        C_LONG=SIMP(statut="f", typ="R", defaut=0.25),
    ),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
