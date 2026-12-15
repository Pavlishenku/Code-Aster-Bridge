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

CALC_TOURBILLON = OPER(
    nom="CALC_TOURBILLON",
    op=65,
    sd_prod=table_sdaster,
    fr=tr(
        "Détachement tourbillonnaire selon l'annexe E de l'EN 1991-1-4 (approche 1) : vitesse "
        "critique, nombre de Scruton, amplitude transversale et force d'inertie par mode ; "
        "vitesse d'apparition du galop (E.2)"
    ),
    reentrant="n",
    regles=(
        UN_PARMI("AMOR_REDUIT", "DECR_LOG"),
        UN_PARMI("FORME", "STROUHAL"),
        ENSEMBLE("STROUHAL", "C_LAT0"),
        UN_PARMI("VITESSE_MOY", "VB_0", "REGION"),
        EXCLUS("C_PROB", "PERIODE_RETOUR"),
        EXCLUS("CATEGORIE_TERRAIN", "Z0"),
        ENSEMBLE("Z0", "Z_MIN"),
    ),
    MODE_MECA=SIMP(statut="o", typ=mode_meca),
    NUME_ORDRE=SIMP(statut="f", typ="I", max="**", validators=NoRepeat()),
    AMOR_REDUIT=SIMP(statut="f", typ="R", max="**", val_min=0.0),
    DECR_LOG=SIMP(statut="f", typ="R", max="**", val_min=0.0),
    GROUP_MA=SIMP(
        statut="o", typ=grma, max="**", fr=tr("Chaîne de mailles segments de l'élément excité")
    ),
    NOM_CMP=SIMP(
        statut="f",
        typ="TXM",
        defaut="DZ",
        into=("DX", "DY", "DZ"),
        fr=tr("Composante du mode perpendiculaire au vent"),
    ),
    MASSE_LINEIQUE=SIMP(statut="f", typ="R", val_min=0.0, fr=tr("Masse équivalente m_e")),
    # cross-section
    LARGEUR=SIMP(statut="o", typ="R", val_min=0.0, fr=tr("Largeur de référence b")),
    FORME=SIMP(statut="f", typ="TXM", into=("RECTANGLE", "CERCLE")),
    b_rectangle=BLOC(
        condition="""equal_to("FORME", "RECTANGLE")""",
        PROFONDEUR=SIMP(statut="o", typ="R", val_min=0.0, fr=tr("Profondeur d dans le vent")),
    ),
    STROUHAL=SIMP(statut="f", typ="R", val_min=0.0),
    C_LAT0=SIMP(statut="f", typ="R", val_min=0.0, fr=tr("Coefficient de force latérale de base")),
    A_G=SIMP(statut="f", typ="R", val_min=0.0, fr=tr("Facteur d'instabilité de galop")),
    VISCOSITE=SIMP(statut="f", typ="R", defaut=15.0e-6, val_min=0.0),
    RHO=SIMP(statut="f", typ="R", defaut=1.25, fr=tr("Masse volumique de l'air")),
    CORRELATION=SIMP(
        statut="f", typ="TXM", defaut="VENTRE_MAX", into=("VENTRE_MAX", "TOUS_VENTRES")
    ),
    # mean wind: constant, or profile of the site as in CALC_VENT
    VITESSE_MOY=SIMP(statut="f", typ="R", val_min=0.0),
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
    # load cycles (E.10)
    DUREE_VIE=SIMP(statut="f", typ="R", defaut=100.0, val_min=0.0, fr=tr("Durée de vie (ans)")),
    EPS_0=SIMP(statut="f", typ="R", defaut=0.3, val_min=0.0),
    NB_CYCLES_MIN=SIMP(statut="f", typ="R", defaut=1.0e4, val_min=0.0),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
