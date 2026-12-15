! --------------------------------------------------------------------
! Copyright (C) 2026 - Anas Hafid
! This file is part of a modified version of code_aster.
!
! code_aster is free software: you can redistribute it and/or modify
! it under the terms of the GNU General Public License as published by
! the Free Software Foundation, either version 3 of the License, or
! (at your option) any later version.
!
! code_aster is distributed in the hope that it will be useful,
! but WITHOUT ANY WARRANTY; without even the implied warranty of
! MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
! GNU General Public License for more details.
!
! You should have received a copy of the GNU General Public License
! along with code_aster.  If not, see <http://www.gnu.org/licenses/>.
! --------------------------------------------------------------------

subroutine op0011()
    use barre_module
    use barre_aster_module
    use poutre_courbe_module, only: pco_elem, pco_load, pco_rigi, pco_station, pco_point, &
                                    pco_add_point, pco_add_seg
    use pco_aster_module, only: pco_curved, pco_cells, pco_analysis_loads
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR POST_BARRE
!
!     Internal forces (N, VY, VZ, MT, MFY, MFZ) and displacements at
!     stations along beam elements (POU_D_E, POU_D_T, POU_D_TGV) of a linear
!     static result, span loads included.
!
!     For each element and order, the state at node 1 is
!       - the force applied at node 1 by the nodes, from SIEF_ELGA at its
!         first point (te0144: -K u at node 1), plus the fixed-end force of
!         the span loads of the tables of CALC_CHAR_BARRE (CHARGE_BARRE,
!         times COEF): the analysis applied their equivalent nodal loads,
!         so the element force K u lacks the fixed-end part;
!       - the displacement of node 1 (DEPL, rotated to the local axes);
!     and barre_module integrates the equilibrium and the kinematics to
!     each station: exact for the polynomial span loads.
!
!     The displacement integrated to node 2 must equal the computed one
!     (DEPL): the relative gap checks that the section and the material
!     read here are those of the analysis (alarm above PRECISION).
!
!     The loads applied inside the elements by the analysis itself
!     (FORCE_POUTRE, PESANTEUR, read from the list of loads of the result
!     with their multiplier functions) are added as span loads, and the
!     thermal strain of the elements (command variable TEMP) to the axial
!     kinematics (CHARGE_CALCUL='OUI', default): the element force K u - F_th
!     of SIEF_ELGA already holds the thermal part.
!
!     POU_D_TGV (non-uniform torsion): SIEF_ELGA is given at the Gauss points,
!     so the force at node 1 of the unloaded element is computed from the
!     nodal displacements and rates of twist (GRX) by the exact solution of
!     barre_module (Timoshenko bending, Vlasov torsion), the fixed-end forces
!     of the span loads being added as above. The check compares SIEF_ELGA at
!     the three Gauss points with this unloaded solution (alarm BARRE_35).
!     The table gets the columns GRX (rate of twist) and BX (bimoment).
!
!     POU_COURBE (circular arc on SEG3): the force at node 2 of the element
!     is computed from the nodal displacements and the loads inside the
!     element (those of the analysis read as te0059 applies them, FORCE_POUTRE,
!     PESANTEUR, PRE_EPSI, thermal strain, and the rows of the tables, whose
!     abscissae and components are along the arc and in its local axes), and
!     poutre_courbe_module gives the exact section forces and, by virtual work,
!     the displacements at the stations (arc abscissa ABSC, point of the arc
!     COOR_*, local axes of the arc at the station for REPERE = 'LOCAL'). The
!     displacement integrated to node 2 is checked against DEPL (BARRE_19).
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterc/r8prem.h"
#include "asterfort/celces.h"
#include "asterfort/cesexi.h"
#include "asterfort/cnocns.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/getvid.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/infniv.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jedetr.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/jexnum.h"
#include "asterfort/rsexch.h"
#include "asterfort/rsorac.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/tbexip.h"
#include "asterfort/tbexve.h"
#include "asterfort/utmess.h"
!
    integer(kind=8), parameter :: nbpara = 20
    character(len=16), parameter :: nompar(nbpara) = (/ &
                                    'NUME_ORDRE      ', 'NUME_MAILLE     ', &
                                    'ABSC            ', 'COOR_X          ', &
                                    'COOR_Y          ', 'COOR_Z          ', &
                                    'N               ', 'VY              ', &
                                    'VZ              ', 'MT              ', &
                                    'MFY             ', 'MFZ             ', &
                                    'DX              ', 'DY              ', &
                                    'DZ              ', 'DRX             ', &
                                    'DRY             ', 'DRZ             ', &
                                    'GRX             ', 'BX              '/)
    character(len=3), parameter :: typpar(nbpara) = (/'I  ', 'I  ', 'R  ', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'R  ', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'R  ', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'R  ', 'R  ', 'R  '/)
    character(len=8), parameter :: nsief(6) = (/'N       ', 'VY      ', 'VZ      ', &
                                                'MT      ', 'MFY     ', 'MFZ     '/)
    character(len=8), parameter :: ndepl(6) = (/'DX      ', 'DY      ', 'DZ      ', &
                                                'DRX     ', 'DRY     ', 'DRZ     '/)
    character(len=2), parameter :: cmpnam(6) = (/'FX', 'FY', 'FZ', 'MX', 'MY', 'MZ'/)
!
    character(len=8) :: resu, result, model, carael, chmat, mesh, k8b, tabl, vk(1)
    character(len=16) :: concep, k16bid, repere, kcal
    character(len=19) :: cham, ces, cns
    character(len=24) :: grma
    integer(kind=8) :: ifm, niv, nbret, nbord, iord, io, ncel, icel, numa, nocc, iocc
    integer(kind=8) :: nrow, i, j, k, nl, nst, ier, ibid, tord(1), jsd, jsl, iad
    integer(kind=8) :: isf(6), idp(6), ncmp, nt, nalarm, nadd, npar, isb, idg, kp, ip
    integer(kind=8) :: vint(2)
    real(kind=8) :: rbid, coef, prec, f1(6), f2(6), fh(6), d1(6), d2(6), s(6), d(6), x
    real(kind=8) :: vreal(18), gap, ref, xg(3), grx, bx, sg(7)
    aster_logical :: lwarp
    complex(kind=8) :: cbid, vc(1)
    integer(kind=8), allocatable :: ordr(:), cells(:), nodes(:, :), rcel(:), rkind(:), rcmp(:)
    integer(kind=8), allocatable :: rocc(:), oord(:, :), nord_occ(:), rrep(:)
    aster_logical :: lrepc
    character(len=8), pointer :: trep(:) => null()
    integer(kind=8), allocatable :: kk(:), cc(:)
    real(kind=8), allocatable :: pgl(:, :, :), rxa(:), rxb(:), rq(:, :), xs(:), xa(:), xb(:)
    real(kind=8), allocatable :: qq(:, :), qn(:, :, :), eth(:)
    type(bar_section), allocatable :: secs(:)
    type(bar_section) :: sec1
    integer(kind=8), pointer :: gma(:) => null(), tnum(:) => null()
    real(kind=8), pointer :: tr(:) => null(), sv(:) => null(), nv(:) => null()
    real(kind=8), pointer :: coor(:) => null()
    character(len=8), pointer :: ttyp(:) => null(), tcmp(:) => null(), sc(:) => null()
    character(len=8), pointer :: nc(:) => null()
    aster_logical, pointer :: nlv(:) => null()
    aster_logical, allocatable :: lcur(:)
    integer(kind=8), allocatable :: ist(:), icu(:), nodes_s(:, :)
    integer(kind=8) :: ncs, ncc, ic
    type(bar_section), allocatable :: secs_s(:)
    real(kind=8), allocatable :: pgl_s(:, :, :), qn_s(:, :, :), eth_s(:), e0c(:, :), fcc(:)
    character(len=8), allocatable :: fnc(:, :), fn_c(:, :)
    real(kind=8), allocatable :: e0_c(:, :), fc_c(:)
    type(pco_elem), allocatable :: els(:), els_c(:)
    type(pco_load), allocatable :: lds(:), lds_c(:)
    type(pco_load) :: ld0
    real(kind=8) :: tinst
    integer(kind=8), pointer :: cnx(:) => null()
!
    call infmaj()
    call infniv(ifm, niv)
    call getres(resu, concep, k16bid)
    call getvid(' ', 'RESULTAT', scal=result, nbret=nbret)
    call getvid(' ', 'CARA_ELEM', scal=carael, nbret=nbret)
    call getvid(' ', 'CHAM_MATER', scal=chmat, nbret=nbret)
    call getvtx(' ', 'GROUP_MA', scal=grma, nbret=nbret)
    call getvtx(' ', 'REPERE', scal=repere, nbret=nbret)
    call getvr8(' ', 'PRECISION', scal=prec, nbret=nbret)
    call getvtx(' ', 'CHARGE_CALCUL', scal=kcal, nbret=nbret)
    call dismoi('MODELE', result, 'RESULTAT', repk=model)
    call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
    k8b = ' '
    rbid = 0.d0
    cbid = dcmplx(0.d0, 0.d0)
!
! - Orders
!
    call getvis(' ', 'NUME_ORDRE', nbval=0, nbret=nbret)
    if (nbret .lt. 0) then
        nbord = -nbret
        allocate (ordr(nbord))
        call getvis(' ', 'NUME_ORDRE', nbval=nbord, vect=ordr, nbret=nbret)
    else
        call rsorac(result, 'LONUTI', 0_8, rbid, k8b, cbid, rbid, k8b, tord, 1_8, ibid)
        nbord = tord(1)
        allocate (ordr(nbord))
        call rsorac(result, 'TOUT_ORDRE', 0_8, rbid, k8b, cbid, rbid, k8b, ordr, nbord, ibid)
    end if
!
! - Elements
!
    call jeexin(jexnom(mesh//'.GROUPEMA', grma), ier)
    if (ier .eq. 0) call utmess('F', 'BARRE_11', sk=grma)
    call jelira(jexnom(mesh//'.GROUPEMA', grma), 'LONUTI', ncel)
    call jeveuo(jexnom(mesh//'.GROUPEMA', grma), 'L', vi=gma)
    allocate (cells(ncel), nodes(2, ncel), secs(ncel), pgl(3, 3, ncel))
    cells = gma(1:ncel)
! curved beams POU_COURBE apart from the straight ones
    allocate (lcur(ncel), els(ncel), lds(ncel), e0c(6, ncel), fnc(3, ncel), fcc(ncel))
    call pco_curved(model, ncel, cells, lcur)
    ncs = count(.not. lcur)
    ncc = count(lcur)
    ist = pack([(i, i=1, ncel)],.not. lcur)
    icu = pack([(i, i=1, ncel)], lcur)
    nodes = 0
    pgl = 0.d0
    if (ncs .gt. 0) then
        allocate (nodes_s(2, ncs), secs_s(ncs), pgl_s(3, 3, ncs))
        call bar_elem_data(model, carael, chmat, ncs, cells(ist), nodes_s, secs_s, pgl_s, &
                           span=ASTER_TRUE)
        nodes(:, ist) = nodes_s
        secs(ist) = secs_s
        pgl(:, :, ist) = pgl_s
        deallocate (nodes_s, secs_s, pgl_s)
    end if
    if (ncc .gt. 0) then
        allocate (els_c(ncc), lds_c(ncc))
        call pco_cells(model, carael, chmat, ncc, cells(icu), els_c)
        els(icu) = els_c
        do ic = 1, ncc
            call jeveuo(jexnum(mesh//'.CONNEX', cells(icu(ic))), 'L', vi=cnx)
            nodes(:, icu(ic)) = cnx(1:2)
        end do
    end if
!
! - Stations (relative abscissae)
!
    call getvr8(' ', 'ABSC_REL', nbval=0, nbret=nbret)
    if (nbret .lt. 0) then
        nst = -nbret
        allocate (xs(nst))
        call getvr8(' ', 'ABSC_REL', nbval=nst, vect=xs, nbret=nbret)
        if (minval(xs) .lt. 0.d0 .or. maxval(xs) .gt. 1.d0) &
            call utmess('F', 'BARRE_12', nr=2, valr=(/minval(xs), maxval(xs)/))
    else
        nst = 11
        call getvis(' ', 'NB_POINT', scal=nst, nbret=nbret)
        allocate (xs(nst))
        do i = 1, nst
            xs(i) = dble(i-1)/dble(nst-1)
        end do
    end if
!
! - Span loads of the tables, rows of the elements posted
!
    call getfac('CHARGE_BARRE', nocc)
    allocate (nord_occ(max(nocc, 1)), oord(max(nbord, 1), max(nocc, 1)))
    nrow = 0
    allocate (rcel(0), rkind(0), rcmp(0), rocc(0), rxa(0), rxb(0), rq(3, 0), rrep(0))
    do iocc = 1, nocc
        call getvid('CHARGE_BARRE', 'TABLE', iocc=iocc, scal=tabl, nbret=nbret)
        call getvr8('CHARGE_BARRE', 'COEF', iocc=iocc, scal=coef, nbret=nbret)
        call getvis('CHARGE_BARRE', 'NUME_ORDRE', iocc=iocc, nbval=0, nbret=nbret)
        nord_occ(iocc) = -nbret
        if (nbret .lt. 0) call getvis('CHARGE_BARRE', 'NUME_ORDRE', iocc=iocc, &
                                      nbval=-nbret, vect=oord(:, iocc), nbret=nbret)
        call tbexve(tabl, 'TYPE', '&&OP0011.TYPE', 'V', nt)
        call jeveuo('&&OP0011.TYPE', 'L', vk8=ttyp)
        call tbexve(tabl, 'NUME_MAILLE', '&&OP0011.MAIL', 'V')
        call jeveuo('&&OP0011.MAIL', 'L', vi=tnum)
        call tbexve(tabl, 'COMPOSANTE', '&&OP0011.CMP', 'V')
        call jeveuo('&&OP0011.CMP', 'L', vk8=tcmp)
! axes of the values (curved cells; absent: local)
        call tbexip(tabl, 'REPERE', lrepc, k8b)
        if (lrepc) then
            call tbexve(tabl, 'REPERE', '&&OP0011.REP', 'V')
            call jeveuo('&&OP0011.REP', 'L', vk8=trep)
        end if
        nadd = count((ttyp(1:nt) .eq. 'PONCT' .or. ttyp(1:nt) .eq. 'REPARTIE') .and. &
                     isin(nt, tnum))
        call grow(nrow+nadd)
        do k = 1, 5
            select case (k)
            case (1)
                call tbexve(tabl, 'ABSC_DEBUT', '&&OP0011.R', 'V')
            case (2)
                call tbexve(tabl, 'ABSC_FIN', '&&OP0011.R', 'V')
            case (3)
                call tbexve(tabl, 'VALE_DEBUT', '&&OP0011.R', 'V')
            case (4)
                call tbexve(tabl, 'VALE_MILIEU', '&&OP0011.R', 'V')
            case (5)
                call tbexve(tabl, 'VALE_FIN', '&&OP0011.R', 'V')
            end select
            call jeveuo('&&OP0011.R', 'L', vr=tr)
            j = nrow
            do i = 1, nt
                if (ttyp(i) .ne. 'PONCT' .and. ttyp(i) .ne. 'REPARTIE') cycle
                if (findloc(cells, tnum(i), 1) .eq. 0) cycle
                j = j+1
                if (k .eq. 1) rxa(j) = tr(i)
                if (k .eq. 2) rxb(j) = tr(i)
                if (k .ge. 3) rq(k-2, j) = coef*tr(i)
                if (k .eq. 1) then
                    rcel(j) = findloc(cells, tnum(i), 1)
                    rkind(j) = 2
                    if (ttyp(i) .eq. 'PONCT') rkind(j) = 1
                    rcmp(j) = findloc(cmpnam, tcmp(i) (1:2), 1)
                    if (rcmp(j) .eq. 0) call utmess('F', 'BARRE_18', nk=2, valk=(/tabl, tcmp(i)/))
                    rocc(j) = iocc
                    rrep(j) = 1
                    if (lrepc) then
                        if (trep(i) .eq. 'GLOBAL') rrep(j) = 2
                        if (trep(i) .eq. 'PROJETE') rrep(j) = 3
                    end if
                end if
            end do
            call jedetr('&&OP0011.R')
        end do
        nrow = nrow+nadd
        call jedetr('&&OP0011.TYPE')
        call jedetr('&&OP0011.MAIL')
        call jedetr('&&OP0011.CMP')
        if (lrepc) call jedetr('&&OP0011.REP')
    end do
!
! - Table
!
    lwarp = .false.
    do icel = 1, ncel
        if (secs(icel)%eiw .gt. 0.d0) lwarp = .true.
    end do
    npar = nbpara-2
    if (lwarp) npar = nbpara
    call tbcrsd(resu, 'G')
    call tbajpa(resu, npar, nompar(1:npar), typpar(1:npar))
    ces = '&&OP0011.SIEF'
    cns = '&&OP0011.DEPL'
    nalarm = 0
    allocate (kk(nrow+6), cc(nrow+6), xa(nrow+6), xb(nrow+6), qq(3, nrow+6))
    allocate (qn(6, 2, ncel), eth(ncel))
    qn = 0.d0
    eth = 0.d0
    do io = 1, nbord
        iord = ordr(io)
        if (kcal .eq. 'OUI' .and. ncs .gt. 0) then
            allocate (qn_s(6, 2, ncs), eth_s(ncs))
            call bar_analysis_loads(result, iord, model, chmat, carael, ncs, cells(ist), &
                                    nodes(:, ist), pgl(:, :, ist), secs(ist), qn_s, eth_s)
            qn(:, :, ist) = qn_s
            eth(ist) = eth_s
            deallocate (qn_s, eth_s)
        end if
        if (ncc .gt. 0) then
            lds_c = ld0
            e0c = 0.d0
            fnc = ' '
            fcc = 0.d0
            if (kcal .eq. 'OUI') then
                allocate (e0_c(6, ncc), fn_c(3, ncc), fc_c(ncc))
                call pco_analysis_loads(result, iord, model, chmat, carael, ncc, cells(icu), &
                                        els_c, lds_c, e0_c, fn_c, fc_c, tinst)
                e0c(:, icu) = e0_c
                fnc(:, icu) = fn_c
                fcc(icu) = fc_c
                deallocate (e0_c, fn_c, fc_c)
            end if
            lds(icu) = lds_c
        end if
        call rsexch(' ', result, 'SIEF_ELGA', iord, cham, ier)
        if (ier .ne. 0) call utmess('F', 'BARRE_16', nk=2, valk=(/result, 'SIEF_ELGA'/), &
                                    si=iord)
        call celces(cham, 'V', ces)
        call jeveuo(ces//'.CESD', 'L', jsd)
        call jeveuo(ces//'.CESL', 'L', jsl)
        call jeveuo(ces//'.CESC', 'L', vk8=sc)
        call jeveuo(ces//'.CESV', 'L', vr=sv)
        do k = 1, 6
            isf(k) = findloc(sc, nsief(k), 1)
        end do
        isb = findloc(sc, 'BX      ', 1)
        call rsexch(' ', result, 'DEPL', iord, cham, ier)
        if (ier .ne. 0) call utmess('F', 'BARRE_16', nk=2, valk=(/result, 'DEPL    '/), &
                                    si=iord)
        call cnocns(cham, 'V', cns)
        call jeveuo(cns//'.CNSC', 'L', vk8=nc)
        call jeveuo(cns//'.CNSV', 'L', vr=nv)
        call jeveuo(cns//'.CNSL', 'L', vl=nlv)
        call jelira(cns//'.CNSC', 'LONMAX', ncmp)
        do k = 1, 6
            idp(k) = findloc(nc, ndepl(k), 1)
        end do
        idg = findloc(nc, 'GRX     ', 1)
        do icel = 1, ncel
            numa = cells(icel)
            if (lcur(icel)) then
                call curved_cell(icel)
                cycle
            end if
            call node_disp(nodes(1, icel), icel, d1)
            call node_disp(nodes(2, icel), icel, d2)
            sec1 = secs(icel)
            sec1%eth = eth(icel)
            if (sec1%eiw .gt. 0.d0) then
! POU_D_TGV: node 1 force of the unloaded element from the displacements
                sec1%gw1 = node_grx(nodes(1, icel))
                sec1%gw2 = node_grx(nodes(2, icel))
                call bar_end_force(sec1, d1, d2, fh, ier)
                if (ier .ne. 0) call utmess('F', 'BARRE_15', sk=int_to_char8(numa))
            else
! node 1 force from SIEF_ELGA (point 1 = node 1: -K u)
                do k = 1, 6
                    iad = 0
                    if (isf(k) .gt. 0) call cesexi('C', jsd, jsl, numa, 1_8, 1_8, isf(k), iad)
                    if (iad .le. 0) call utmess('F', 'BARRE_17', sk=int_to_char8(numa), &
                                                si=iord)
                    fh(k) = -sv(iad)
                end do
            end if
! span loads of this element applying to this order
            nl = 0
            do j = 1, nrow
                if (rcel(j) .ne. icel) cycle
                if (nord_occ(rocc(j)) .gt. 0) then
                    if (findloc(oord(1:nord_occ(rocc(j)), rocc(j)), iord, 1) .eq. 0) cycle
                end if
                nl = nl+1
                kk(nl) = rkind(j)
                cc(nl) = rcmp(j)
                xa(nl) = rxa(j)
                xb(nl) = rxb(j)
                qq(:, nl) = rq(:, j)
            end do
! loads of the analysis inside the element: linear between the nodes
            do k = 1, 6
                if (qn(k, 1, icel) .eq. 0.d0 .and. qn(k, 2, icel) .eq. 0.d0) cycle
                nl = nl+1
                kk(nl) = 2
                cc(nl) = k
                xa(nl) = 0.d0
                xb(nl) = secs(icel)%l
                qq(1, nl) = qn(k, 1, icel)
                qq(2, nl) = 0.5d0*(qn(k, 1, icel)+qn(k, 2, icel))
                qq(3, nl) = qn(k, 2, icel)
            end do
            f1 = fh
            if (nl .gt. 0) then
                call bar_fixed_end(secs(icel), nl, kk, cc, xa, xb, qq, f2, s, ier)
                if (ier .ne. 0) call utmess('F', 'BARRE_15', sk=int_to_char8(numa))
                f1 = f1+f2
            end if
            if (sec1%eiw .gt. 0.d0) then
! POU_D_TGV: SIEF_ELGA at the Gauss points (FPG3) against the unloaded solution
                gap = 0.d0
                ref = 0.d0
                do kp = 1, 3
                    x = 0.5d0*secs(icel)%l*(1.d0+dble(kp-2)*sqrt(0.6d0))
                    call bar_state(sec1, 0_8, kk, cc, xa, xb, qq, fh, d1, x, s, d, grx, bx)
                    sg(1:6) = s
                    sg(4) = sec1%gj*grx
                    sg(7) = bx
                    do k = 1, 7
                        ip = isb
                        if (k .le. 6) ip = isf(k)
                        iad = 0
                        if (ip .gt. 0) call cesexi('C', jsd, jsl, numa, kp, 1_8, ip, iad)
                        if (iad .le. 0) call utmess('F', 'BARRE_17', sk=int_to_char8(numa), &
                                                    si=iord)
                        gap = max(gap, abs(sv(iad)-sg(k)))
                        ref = max(ref, abs(sv(iad)))
                    end do
                end do
                if (ref .gt. r8prem() .and. gap .gt. prec*ref) then
                    nalarm = nalarm+1
                    if (nalarm .le. 10) call utmess('A', 'BARRE_35', sk=int_to_char8(numa), &
                                                    si=iord, sr=gap/ref)
                end if
            else
! closure at node 2
                call bar_state(sec1, nl, kk, cc, xa, xb, qq, f1, d1, secs(icel)%l, s, d)
                ref = max(maxval(abs(d1(1:3))), maxval(abs(d2(1:3))))+ &
                      secs(icel)%l*max(maxval(abs(d1(4:6))), maxval(abs(d2(4:6))))
                gap = maxval(abs(d(1:3)-d2(1:3)))+secs(icel)%l*maxval(abs(d(4:6)-d2(4:6)))
                if (ref .gt. r8prem() .and. gap .gt. prec*ref) then
                    nalarm = nalarm+1
                    if (nalarm .le. 10) call utmess('A', 'BARRE_19', sk=int_to_char8(numa), &
                                                    si=iord, sr=gap/ref)
                end if
            end if
            if (niv .ge. 2) write (ifm, '(A,2I8,ES12.4)') 'POST_BARRE gap ', iord, numa, &
                gap/max(ref, r8prem())
! stations
            do i = 1, nst
                x = xs(i)*secs(icel)%l
                call bar_state(sec1, nl, kk, cc, xa, xb, qq, f1, d1, x, s, d, grx, bx)
                if (repere .eq. 'GLOBAL') then
                    d(1:3) = matmul(transpose(pgl(:, :, icel)), d(1:3))
                    d(4:6) = matmul(transpose(pgl(:, :, icel)), d(4:6))
                end if
                xg = coor(3*(nodes(1, icel)-1)+1:3*nodes(1, icel))+xs(i)* &
                     (coor(3*(nodes(2, icel)-1)+1:3*nodes(2, icel))- &
                      coor(3*(nodes(1, icel)-1)+1:3*nodes(1, icel)))
                vint(1) = iord
                vint(2) = numa
                vreal(1) = x
                vreal(2:4) = xg
                vreal(5:10) = s
                vreal(11:16) = d
                vreal(17) = grx
                vreal(18) = bx
                call tbajli(resu, npar, nompar(1:npar), vint, vreal, vc, vk, 0_8)
            end do
        end do
        call detrsd('CHAM_ELEM_S', ces)
        call detrsd('CHAM_NO_S', cns)
    end do
!
contains
!
! Rate of twist (GRX) of node ino, zero where absent
    function node_grx(ino) result(v)
        integer(kind=8), intent(in) :: ino
        real(kind=8) :: v
        v = 0.d0
        if (idg .eq. 0) return
        if (nlv((ino-1)*ncmp+idg)) v = nv((ino-1)*ncmp+idg)
    end function node_grx
!
! POU_COURBE element icel at the order iord: rows of the stations
    subroutine curved_cell(icel)
        integer(kind=8), intent(in) :: icel
        type(pco_load) :: ld
        real(kind=8) :: dg(12), k22(6, 6), g(12, 6), kel(12, 12), sv(nst), sl(6, nst)
        real(kind=8) :: w(6, nst), lam(3, 3), xp(3), pv(6), leng
        integer(kind=8) :: m, jr
        leng = els(icel)%leng
        call node_glob(nodes(1, icel), dg(1:6))
        call node_glob(nodes(2, icel), dg(7:12))
        call pco_rigi(els(icel), k22, g, kel, ier)
        if (ier .ne. 0) call utmess('F', 'POUTRECOURBE_2', sk=int_to_char8(numa))
        ld = lds(icel)
! rows of the tables applying to this order (local axes of the arc)
        do jr = 1, nrow
            if (rcel(jr) .ne. icel) cycle
            if (nord_occ(rocc(jr)) .gt. 0) then
                if (findloc(oord(1:nord_occ(rocc(jr)), rocc(jr)), iord, 1) .eq. 0) cycle
            end if
            if (rkind(jr) .eq. 1) then
                pv = 0.d0
                pv(rcmp(jr)) = rq(1, jr)
                call pco_add_point(ld, rxa(jr), pv, rrep(jr))
            else
                call pco_add_seg(ld, rcmp(jr), rxa(jr), rxb(jr), rq(:, jr), rrep(jr))
            end if
        end do
        sv = xs*leng
        if (fnc(1, icel) .ne. ' ') then
            call pco_station(els(icel), k22, g, ld, e0c(:, icel), dg, nst, sv, sl, w, gap, &
                             fnc(:, icel), tinst, fcc(icel))
        else
            call pco_station(els(icel), k22, g, ld, e0c(:, icel), dg, nst, sv, sl, w, gap)
        end if
        ref = max(maxval(abs(dg(1:3))), maxval(abs(dg(7:9))))+ &
              leng*max(maxval(abs(dg(4:6))), maxval(abs(dg(10:12))))
        if (ref .gt. r8prem() .and. gap .gt. prec*ref) then
            nalarm = nalarm+1
            if (nalarm .le. 10) call utmess('A', 'BARRE_19', sk=int_to_char8(numa), si=iord, &
                                            sr=gap/ref)
        end if
        if (niv .ge. 2) write (ifm, '(A,2I8,ES12.4)') 'POST_BARRE gap ', iord, numa, &
            gap/max(ref, r8prem())
        do m = 1, nst
            call pco_point(els(icel), sv(m), xp, lam)
            if (repere .ne. 'GLOBAL') then
                w(1:3, m) = matmul(transpose(lam), w(1:3, m))
                w(4:6, m) = matmul(transpose(lam), w(4:6, m))
            end if
            vint(1) = iord
            vint(2) = numa
            vreal(1) = sv(m)
            vreal(2:4) = xp
            vreal(5:10) = sl(:, m)
            vreal(11:16) = w(:, m)
            vreal(17:18) = 0.d0
            call tbajli(resu, npar, nompar(1:npar), vint, vreal, vc, vk, 0_8)
        end do
    end subroutine curved_cell
!
! Global displacement of node ino
    subroutine node_glob(ino, ug)
        integer(kind=8), intent(in) :: ino
        real(kind=8), intent(out) :: ug(6)
        integer(kind=8) :: m
        do m = 1, 6
            ug(m) = 0.d0
            if (idp(m) .eq. 0) cycle
            if (nlv((ino-1)*ncmp+idp(m))) ug(m) = nv((ino-1)*ncmp+idp(m))
        end do
    end subroutine node_glob
!
! Local displacement of node ino of the element icel
    subroutine node_disp(ino, icel, dl)
        integer(kind=8), intent(in) :: ino, icel
        real(kind=8), intent(out) :: dl(6)
        real(kind=8) :: ug(6)
        integer(kind=8) :: m
        do m = 1, 6
            ug(m) = 0.d0
            if (idp(m) .eq. 0) cycle
            if (nlv((ino-1)*ncmp+idp(m))) ug(m) = nv((ino-1)*ncmp+idp(m))
        end do
        dl(1:3) = matmul(pgl(:, :, icel), ug(1:3))
        dl(4:6) = matmul(pgl(:, :, icel), ug(4:6))
    end subroutine node_disp
!
    function isin(n, num) result(l)
        integer(kind=8), intent(in) :: n, num(n)
        aster_logical :: l(n)
        integer(kind=8) :: m
        do m = 1, n
            l(m) = findloc(cells, num(m), 1) .gt. 0
        end do
    end function isin
!
    subroutine grow(m)
        integer(kind=8), intent(in) :: m
        integer(kind=8), allocatable :: ti(:)
        real(kind=8), allocatable :: t1(:), t2(:, :)
        integer(kind=8) :: n0
        n0 = size(rcel)
        if (m .le. n0) return
        allocate (ti(m))
        ti(1:n0) = rcel
        call move_alloc(ti, rcel)
        allocate (ti(m))
        ti(1:n0) = rkind
        call move_alloc(ti, rkind)
        allocate (ti(m))
        ti(1:n0) = rcmp
        call move_alloc(ti, rcmp)
        allocate (ti(m))
        ti(1:n0) = rocc
        call move_alloc(ti, rocc)
        allocate (ti(m))
        ti(1:n0) = rrep
        call move_alloc(ti, rrep)
        allocate (t1(m))
        t1(1:n0) = rxa
        call move_alloc(t1, rxa)
        allocate (t1(m))
        t1(1:n0) = rxb
        call move_alloc(t1, rxb)
        allocate (t2(3, m))
        t2(:, 1:n0) = rq
        call move_alloc(t2, rq)
    end subroutine grow
!
end subroutine op0011
