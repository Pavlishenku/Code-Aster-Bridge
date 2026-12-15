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
"""CALC_TRAFIC_NL: traffic placement on the tangent influence lines or surfaces of an
equilibrium state, checked by nonlinear computations.

Iteration k: influence line or surface of the effect on the tangent stiffness
of the state k (CALC_MATR_TANG, CALC_LIGNE_INFL or CALC_SURF_INFL,
CALC_EFFORT_TANG), placement of the load on it (CALC_TRAFIC), nonlinear
computation of the placement from the permanent state (AFFE_CHAR_TRAFIC,
STAT_NON_LINE). The state k + 1 is the
loaded state of the placement k: about it, the line is the derivative of the
effect, and the placement on it the best one to first order. The iteration
stops when a placement is proposed again: converged if it is the placement
of the previous iteration, a cycle otherwise. The placement retained is the
most unfavourable one among those computed nonlinearly. Each traffic load has
its own iteration; the line or surface of the permanent state is shared.
"""

from ..Cata.Syntax import _F
from ..CodeCommands import (
    AFFE_CHAR_TRAFIC,
    CALC_CHAMP,
    CALC_EFFORT_TANG,
    CALC_LIGNE_INFL,
    CALC_MATR_TANG,
    CALC_SURF_INFL,
    CALC_TRAFIC,
    CREA_TABLE,
    DEFI_FONCTION,
    DEFI_LIST_REEL,
    NUME_DDL,
    RECU_FONCTION,
    STAT_NON_LINE,
)
from ..Messages import UTMESS
from ..Utilities import force_list

_LINE = "EFFET"


def _kw(occ):
    return {key: value for key, value in occ.items() if value is not None}


def _post(resu, effet, inst=None):
    """Result carrying the field of the effect (computed if needed)."""
    field = effet["NOM_CHAM"]
    if field in ("DEPL", "SIEF_ELGA"):
        return resu
    kw = dict(RESULTAT=resu)
    if inst is not None:
        kw["INST"] = inst
    if field == "REAC_NODA":
        kw["FORCE"] = "REAC_NODA"
    else:
        kw["CONTRAINTE"] = "EFGE_ELNO"
    return CALC_CHAMP(**kw)


def _function(resu, effet, inst=None):
    """Effect as a function of INST (all the storage indexes, or inst)."""
    kw = dict(RESULTAT=resu, NOM_CHAM=effet["NOM_CHAM"], NOM_CMP=effet["NOM_CMP"])
    for key in ("GROUP_NO", "GROUP_MA", "POINT"):
        if effet.get(key) is not None:
            kw[key] = effet[key]
    if inst is not None:
        kw["INST"] = inst
    return RECU_FONCTION(**kw)


def _placement(table, load, extremum):
    """Extreme of the table, its position and its nodal forces (rank, force)."""
    values = table.EXTR_TABLE().values()
    value, absc, ordo, sens, forces = None, None, None, None, []
    for i, ext in enumerate(values["EXTREMUM"]):
        if values["LIGNE"][i].strip() != _LINE or values["CHARGE"][i].strip() != load:
            continue
        if ext is None:
            value = values[extremum][i]
            if "ABSC_" + extremum in values:
                absc = values["ABSC_" + extremum][i]
            if "ORDO_" + extremum in values:
                ordo = values["ORDO_" + extremum][i]
            if "SENS_" + extremum in values:
                sens = values["SENS_" + extremum][i]
        elif ext.strip() == extremum:
            forces.append((values["RANG"][i], values["FORCE"][i]))
    if not forces:
        UTMESS("F", "TRAFICNL_1", valk=(load, extremum))
    return value, (absc, ordo, sens), sorted(forces)


def _same(forces, other, prec):
    if other is None or [r for r, _ in forces] != [r for r, _ in other]:
        return False
    scale = max(abs(f) for _, f in forces)
    return all(abs(f - g) <= prec * scale for (_, f), (_, g) in zip(forces, other))


class _Iteration:
    """Placement of the traffic loads on the tangent lines or surfaces of the
    successive states, checked by nonlinear computations."""

    def __init__(self, args):
        etat = args["ETAT"][0] if isinstance(args["ETAT"], (list, tuple)) else args["ETAT"]
        self.resu = etat["RESULTAT"]
        index = self.resu.getLastIndex()
        self.t0 = etat.get("INST", self.resu.getTime(index))
        index = self.resu.getIndexFromParameter("INST", self.t0, "RELATIF", 1.0e-6)
        self.model = self.resu.getModel(index)
        self.common = dict(MODELE=self.model, CHAM_MATER=self.resu.getMaterialField(index))
        cara = self.resu.getElementaryCharacteristics(index)
        if cara is not None:
            self.common["CARA_ELEM"] = cara
        self.args = args
        self.surface = args["INFLUENCE"] == "SURFACE"
        self.effet = _kw(force_list(args["EFFET"])[0])
        self.extremum = args["EXTREMUM"]
        self.compor = [_F(**_kw(occ)) for occ in force_list(args["COMPORTEMENT"])]
        self.excit = [
            dict(CHARGE=occ["CHARGE"], TYPE_CHARGE=occ.get("TYPE_CHARGE", "FIXE_CSTE"))
            for occ in force_list(args["EXCIT"])
        ]
        self.nume = NUME_DDL(MODELE=self.model, CHARGE=[occ["CHARGE"] for occ in self.excit])
        self.ramp = DEFI_FONCTION(NOM_PARA="INST", VALE=(self.t0, 0.0, self.t0 + 1.0, 1.0))
        self.times = DEFI_LIST_REEL(
            DEBUT=self.t0, INTERVALLE=_F(JUSQU_A=self.t0 + 1.0, NOMBRE=args["NB_PAS"])
        )
        self.base = _function(_post(self.resu, self.effet, self.t0), self.effet, self.t0)
        self.base = self.base.Ordo()[0]
        self.vehicles = None
        if args.get("VEHICULE") is not None:
            self.vehicles = [_F(**_kw(occ)) for occ in force_list(args["VEHICULE"])]
        self.initial = None

    def influence(self, state, tstate):
        """Function of the effect on the tangent line or surface of a state."""
        if state is self.resu and self.initial is not None:
            return self.initial
        matr = CALC_MATR_TANG(
            RESULTAT=state,
            INST=tstate,
            COMPORTEMENT=self.compor,
            NUME_DDL=self.nume,
            EXCIT=[_F(**occ) for occ in self.excit],
        )
        kw = dict(
            MATR_RIGI=matr,
            GROUP_NO=self.args["GROUP_NO"],
            DIRECTION=self.args["DIRECTION"],
            **{key: value for key, value in self.common.items() if key != "MODELE"},
        )
        lines = CALC_SURF_INFL(**kw) if self.surface else CALC_LIGNE_INFL(**kw)
        if self.effet["NOM_CHAM"] in ("EFGE_ELNO", "SIEF_ELGA"):
            lines = CALC_EFFORT_TANG(
                ETAT=_F(RESULTAT=state, INST=tstate), COMPORTEMENT=self.compor, RESULTAT=lines
            )
            if self.effet["NOM_CHAM"] == "EFGE_ELNO":
                lines = CALC_CHAMP(reuse=lines, RESULTAT=lines, CONTRAINTE="EFGE_ELNO")
        func = _function(lines, self.effet)
        if state is self.resu:
            self.initial = func
        return func

    def place(self, func, occ):
        """Placement of one load on a line or surface (CALC_TRAFIC table)."""
        kw = dict(CHARGE=_F(**_kw(occ)), DETAIL="OUI")
        if self.vehicles is not None:
            kw["VEHICULE"] = self.vehicles
        if self.surface:
            kw["SURFACE_INFL"] = _F(
                FONCTION=func,
                MAILLAGE=self.model.getMesh(),
                GROUP_NO=self.args["GROUP_NO"],
                NOM=_LINE,
            )
            if self.args.get("CHAUSSEE") is not None:
                kw["CHAUSSEE"] = self.args["CHAUSSEE"]
        else:
            kw["LIGNE_INFL"] = _F(FONCTION=func, NOM=_LINE)
        return CALC_TRAFIC(**kw)

    def nonlinear(self, table, load):
        """Nonlinear computation of a placement from the permanent state."""
        char = AFFE_CHAR_TRAFIC(
            MODELE=self.model,
            TABLE=table,
            LIGNE=_LINE,
            CHARGE=load,
            EXTREMUM=self.extremum,
            GROUP_NO=self.args["GROUP_NO"],
            DIRECTION=self.args["DIRECTION"],
        )
        snl = dict(
            ETAT_INIT=_F(EVOL_NOLI=self.resu, INST=self.t0),
            EXCIT=[_F(**occ) for occ in self.excit] + [_F(CHARGE=char, FONC_MULT=self.ramp)],
            COMPORTEMENT=self.compor,
            INCREMENT=_F(LIST_INST=self.times),
            **self.common,
        )
        if self.args.get("CONVERGENCE") is not None:
            snl["CONVERGENCE"] = [_F(**_kw(occ)) for occ in force_list(self.args["CONVERGENCE"])]
        nonlin = STAT_NON_LINE(**snl)
        t1 = self.t0 + 1.0
        return (
            nonlin,
            _function(_post(nonlin, self.effet, t1), self.effet, t1).Ordo()[0] - self.base,
        )

    def run(self, occ):
        """Iteration of one load: rows, nonlinear placements, index of the retained one."""
        load = occ["NOM"]
        prec = self.args["PRECISION"]
        state, tstate = self.resu, self.t0
        rows, evaluated, previous, converged, repeat = [], [], None, False, False
        for it in range(1, self.args["ITER_MAXI"] + 1):
            table = self.place(self.influence(state, tstate), occ)
            tang, where, forces = _placement(table, load, self.extremum)
            known = [k for k, (f, _, _) in enumerate(evaluated) if _same(forces, f, prec)]
            if known:
                repeat = True
                converged = _same(forces, previous, prec)
                rows.append((it, tang, evaluated[known[0]][1], where, None))
                break
            nonlin, value = self.nonlinear(table, load)
            UTMESS("I", "TRAFICNL_5", valk=load, vali=it, valr=(tang, value))
            evaluated.append((forces, value, nonlin))
            rows.append((it, tang, value, where, len(evaluated) - 1))
            previous = forces
            state, tstate = nonlin, self.t0 + 1.0
        if not repeat:
            UTMESS("A", "TRAFICNL_3", valk=load, vali=self.args["ITER_MAXI"])
        elif not converged:
            UTMESS("A", "TRAFICNL_2", valk=load)
        sign = 1.0 if self.extremum == "MAX" else -1.0
        best = max(range(len(evaluated)), key=lambda k: sign * evaluated[k][1])
        return rows, evaluated, best, converged


def calc_trafic_nl_ops(self, **args):
    """Execute the command."""
    args = _kw(args)
    iteration = _Iteration(args)
    sign = 1.0 if args["EXTREMUM"] == "MAX" else -1.0
    table, governing = [], None
    for occ in force_list(args["CHARGE"]):
        rows, evaluated, best, converged = iteration.run(occ)
        # the placement retained is flagged on the row where it was computed,
        # not on the row that proposes it again
        for it, tang, value, where, k in rows:
            table.append([occ["NOM"], it, tang, value, where, k == best, converged])
        value, result = evaluated[best][1], evaluated[best][2]
        if governing is None or sign * value > sign * governing[0]:
            governing = (value, result, occ["NOM"])
    if args.get("RESU_NL") is not None:
        self.register_result(governing[1], args["RESU_NL"])
    columns = [
        _F(PARA="CHARGE", LISTE_K=[r[0] for r in table], TYPE_K="K24"),
        _F(PARA="NUME_ITER", LISTE_I=[r[1] for r in table]),
        _F(PARA="EFFET_TANG", LISTE_R=[r[2] for r in table]),
        _F(PARA="EFFET_NL", LISTE_R=[r[3] for r in table]),
        _F(PARA="ABSC", LISTE_R=[r[4][0] if r[4][0] is not None else 0.0 for r in table]),
    ]
    if iteration.surface:
        columns.append(
            _F(PARA="ORDONNEE", LISTE_R=[r[4][1] if r[4][1] is not None else 0.0 for r in table])
        )
    columns += [
        _F(PARA="SENS", LISTE_K=[(r[4][2] or "-").strip() for r in table]),
        _F(PARA="RETENU", LISTE_K=["OUI" if r[5] else "NON" for r in table]),
        _F(PARA="CONVERGE", LISTE_K=["OUI" if r[6] else "NON" for r in table]),
        _F(
            PARA="ENVELOPPE",
            LISTE_K=["OUI" if r[5] and r[0] == governing[2] else "NON" for r in table],
        ),
    ]
    return CREA_TABLE(LISTE=columns)
