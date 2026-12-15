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
"""CALC_COMB_NL: combinations of actions computed one by one in nonlinear
analysis, and envelope of a field over these computations.

Each combination k of TABLE_COEF (explicit coefficients a_kj, format
POST_COMBINAISON of CALC_COMB_EUROCODE) is one STAT_NON_LINE computation where
the loads of the case j grow from 0 to a_kj times their value, the loads of
EXCIT keeping the coefficient 1. Superposition does not hold: the combination
is the response to the combined loads, not the combination of the responses.

With ETAT, every combination starts from an equilibrium state (the final state
of a construction staging, CALC_PHASAGE): the loads of the cases of
ETAT/NOM_CAS, in the state with the coefficient 1, go from 1 to a_kj times
their value, those of the other cases from 0 to a_kj times, and the loads of
EXCIT (the other loads of the state) stay constant.

The cases of CAS_VARIABLE are variable actions, present only where they are
unfavourable (EN 1990 6.4.3.2): every combination is also computed without
each subset of its variable cases, at full value or absent, a variable action
having no intermediate value. Identical sets of coefficients are computed once.

The envelope is computed by CALC_ENVELOPPE on a table where every computed
combination is a single case of coefficient 1 (its nonlinear result): the
extremes over the combinations and the concomitant components of the
governing one.
"""

from itertools import combinations

from ..Cata.Syntax import _F
from ..CodeCommands import CALC_CHAMP, CALC_ENVELOPPE, CREA_TABLE, DEFI_FONCTION, DEFI_LIST_REEL
from ..CodeCommands import STAT_NON_LINE
from ..Messages import UTMESS
from ..Utilities import force_list

_MAX_VARIANTS = 64


def _kw(occ):
    return {key: value for key, value in occ.items() if value is not None}


def _coefficients(table, names):
    """Combinations of the table: list of (name, {case: coefficient})."""
    values = table.EXTR_TABLE().values()
    if "NOM_COMB" not in values:
        UTMESS("F", "COMBNL_1")
    cases = [key for key in values if key != "NOM_COMB"]
    combs = []
    for row, name in enumerate(values["NOM_COMB"]):
        name = name.strip()
        if names and name not in names:
            continue
        combs.append((name, {case: values[case][row] or 0.0 for case in cases}))
    missing = [name for name in names if name not in [comb for comb, _ in combs]]
    if missing:
        UTMESS("F", "COMBNL_2", valk=missing[0])
    return cases, combs


def _variants(combs, variable):
    """Combinations without each subset of their variable cases, identical
    sets of coefficients computed once: list of (name, {case: coefficient})."""
    out, seen = [], set()
    for name, coefs in combs:
        present = [case for case in variable if coefs.get(case, 0.0) != 0.0]
        if 2 ** len(present) > _MAX_VARIANTS:
            UTMESS("F", "COMBNL_6", valk=name, vali=(len(present), 2 ** len(present)))
        for size in range(len(present) + 1):
            for removed in combinations(present, size):
                coef = dict(coefs)
                for case in removed:
                    coef[case] = 0.0
                key = tuple(sorted((case, value) for case, value in coef.items() if value != 0.0))
                if key in seen:
                    continue
                seen.add(key)
                label = name if not removed else name + "/-" + "-".join(removed)
                if len(label) > 24:
                    label = "%s/V%d" % (name[:18], len(out) + 1)
                out.append((label, coef))
    return out


def _field(resu, field):
    """Compute the field of the envelope if it is not a result of STAT_NON_LINE."""
    if field == "REAC_NODA":
        return CALC_CHAMP(reuse=resu, RESULTAT=resu, FORCE="REAC_NODA")
    if field in ("EFGE_ELNO", "SIEF_ELNO"):
        return CALC_CHAMP(reuse=resu, RESULTAT=resu, CONTRAINTE=field)
    if field == "EFGE_NOEU":
        resu = CALC_CHAMP(reuse=resu, RESULTAT=resu, CONTRAINTE="EFGE_ELNO")
        return CALC_CHAMP(reuse=resu, RESULTAT=resu, CONTRAINTE="EFGE_NOEU")
    return resu


def calc_comb_nl_ops(self, **args):
    """Execute the command."""
    args = _kw(args)
    names = list(force_list(args.get("NOM_COMB", [])))
    cases, combs = _coefficients(args["TABLE_COEF"], names)
    loads = {}
    for occ in force_list(args["AFFE"]):
        if occ["NOM_CAS"] in loads:
            UTMESS("F", "COMBNL_3", valk=occ["NOM_CAS"])
        loads[occ["NOM_CAS"]] = [
            dict(CHARGE=load, TYPE_CHARGE=occ.get("TYPE_CHARGE", "FIXE_CSTE"))
            for load in force_list(occ["CHARGE"])
        ]
    fixed = [
        dict(CHARGE=occ["CHARGE"], TYPE_CHARGE=occ.get("TYPE_CHARGE", "FIXE_CSTE"))
        for occ in force_list(args.get("EXCIT", []))
    ]
    variable = list(force_list(args.get("CAS_VARIABLE", [])))
    for case in variable:
        if case not in cases:
            UTMESS("F", "COMBNL_7", valk=(case, "CAS_VARIABLE"))

    # initial state: the stress-free state at 0, or the state of ETAT
    etat = args.get("ETAT")
    if etat is not None:
        etat = _kw(etat[0] if isinstance(etat, (list, tuple)) else etat)
        resu0 = etat["RESULTAT"]
        t0 = etat.get("INST", resu0.getTime(resu0.getLastIndex()))
        duree = etat["DUREE"]
        if duree <= 0.0:
            UTMESS("F", "COMBNL_8", valr=duree)
        in_state = list(force_list(etat.get("NOM_CAS", [])))
        for case in in_state:
            if case not in cases:
                UTMESS("F", "COMBNL_7", valk=(case, "ETAT/NOM_CAS"))
    else:
        resu0, t0, duree, in_state = None, 0.0, 1.0, []
    t1 = t0 + duree

    common = dict(MODELE=args["MODELE"], CHAM_MATER=args["CHAM_MATER"])
    if args.get("CARA_ELEM") is not None:
        common["CARA_ELEM"] = args["CARA_ELEM"]
    compor = [_F(**_kw(occ)) for occ in force_list(args["COMPORTEMENT"])]
    times = DEFI_LIST_REEL(DEBUT=t0, INTERVALLE=_F(JUSQU_A=t1, NOMBRE=args["NB_PAS"]))
    ramp = DEFI_FONCTION(NOM_PARA="INST", VALE=(t0, 0.0, t1, 1.0))

    affe, rows = [], {"NOM_COMB": [], "NOM_CAS": [], "COEF_MINI": [], "COEF_MAXI": []}
    for k, (name, coefs) in enumerate(_variants(combs, variable)):
        if resu0 is None:
            excit = [_F(FONC_MULT=ramp, **load) for load in fixed]
        else:
            excit = [_F(**load) for load in fixed]
        for case, coef in coefs.items():
            # coefficient of the case at the start (in the state or not) and
            # at the end of the combination
            base = 1.0 if case in in_state else 0.0
            if coef == 0.0 and base == 0.0:
                continue
            if case not in loads:
                UTMESS("F", "COMBNL_4", valk=(case, name))
            mult = DEFI_FONCTION(NOM_PARA="INST", VALE=(t0, base, t1, coef))
            excit.extend(_F(FONC_MULT=mult, **load) for load in loads[case])
        snl = dict(EXCIT=excit, COMPORTEMENT=compor, INCREMENT=_F(LIST_INST=times), **common)
        if resu0 is not None:
            snl["ETAT_INIT"] = _F(EVOL_NOLI=resu0, INST=t0)
        for key in ("CONVERGENCE", "NEWTON"):
            if args.get(key) is not None:
                snl[key] = [_F(**_kw(occ)) for occ in force_list(args[key])]
        resu = _field(STAT_NON_LINE(**snl), args["NOM_CHAM"])
        UTMESS("I", "COMBNL_5", valk=name)
        case = "C%d" % (k + 1)
        affe.append(_F(NOM_CAS=case, RESULTAT=resu, INST=t1))
        for key, value in (("NOM_COMB", name), ("NOM_CAS", case), ("COEF_MINI", 1.0)):
            rows[key].append(value)
        rows["COEF_MAXI"].append(1.0)

    table = CREA_TABLE(
        LISTE=(
            _F(PARA="NOM_COMB", LISTE_K=rows["NOM_COMB"], TYPE_K="K24"),
            _F(PARA="NOM_CAS", LISTE_K=rows["NOM_CAS"], TYPE_K="K24"),
            _F(PARA="COEF_MINI", LISTE_R=rows["COEF_MINI"]),
            _F(PARA="COEF_MAXI", LISTE_R=rows["COEF_MAXI"]),
        )
    )
    env = {key: args[key] for key in ("NOM_CMP", "GROUP_MA", "GROUP_NO") if key in args}
    return CALC_ENVELOPPE(TABLE_COMB=table, AFFE=affe, NOM_CHAM=args["NOM_CHAM"], **env)
