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

# Messages of CALC_ENVELOPPE.

from ..Utilities import _

cata_msg = {
    1: _(
        """
La table %(k1)s n'a pas les colonnes NOM_COMB, NOM_CAS, COEF_MINI, COEF_MAXI
(table de CALC_COMB_EUROCODE au format INTERVALLE).
"""
    ),
    2: _(
        """
Le cas %(k1)s est cité plusieurs fois sous AFFE.
"""
    ),
    3: _(
        """
Le cas %(k1)s de la combinaison %(k2)s n'est pas défini sous AFFE.
"""
    ),
    4: _(
        """
Aucune combinaison de la table ne correspond à la situation %(k1)s.
"""
    ),
    5: _(
        """
Cas %(k1)s : l'instant %(r1)f n'est pas trouvé (ou l'est plusieurs fois) dans le résultat.
"""
    ),
    6: _(
        """
Cas %(k1)s : le champ %(k2)s n'existe pas au numéro d'ordre %(i1)d du résultat.
"""
    ),
    7: _(
        """
Cas %(k1)s : le champ n'est pas de même nature (aux noeuds ou par éléments) que celui du
premier cas.
"""
    ),
    8: _(
        """
La composante %(k1)s n'existe pas dans le champ %(k2)s du premier cas.
"""
    ),
    9: _(
        """
Le groupe %(k1)s n'existe pas dans le maillage %(k2)s.
"""
    ),
    10: _(
        """
Les cas sont des résultats : NOM_CHAM est obligatoire.
"""
    ),
    11: _(
        """
Cas %(k1)s : les cas sont tous des résultats (RESULTAT) ou tous des tables (TABLE).
"""
    ),
    12: _(
        """
Les cas sont des tables : NOM_PARA (colonnes réelles à envelopper) est obligatoire.
"""
    ),
    13: _(
        """
Cas %(k1)s : la table n'a pas de colonne %(k2)s du type attendu (NUME_ORDRE entière,
NOM_PARA réelles, PARA_CLE entières ou réelles).
"""
    ),
    14: _(
        """
Cas %(k1)s : les lignes de la table ne correspondent pas à celles du premier cas (nombre
de lignes ou valeurs de PARA_CLE).
"""
    ),
    15: _(
        """
Cas %(k1)s : le champ de RESULTAT_REFE n'a pas la même structure que celui de
RESULTAT (même modèle et mêmes composantes attendus).
"""
    ),
}
