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
!
subroutine linfmb(raide, chmat, carael, grno, dire, resu)
!
    use barre_module
    use barre_aster_module
    implicit none
#include "jeveux.h"
#include "asterc/r8prem.h"
#include "asterfort/cresol.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterc/getfac.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infniv.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jedetr.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/jexnum.h"
#include "asterfort/mrmult.h"
#include "asterfort/mtcopy.h"
#include "asterfort/mtdefs.h"
#include "asterfort/mtdscr.h"
#include "asterfort/posddl.h"
#include "asterfort/preres.h"
#include "asterfort/resoud.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/utmess.h"
#include "asterfort/vtcrem.h"
!
    character(len=19), intent(in) :: raide
    character(len=8), intent(in) :: chmat, carael, resu
    character(len=24), intent(in) :: grno
    real(kind=8), intent(in) :: dire(3)
!
! ----------------------------------------------------------------------
!
!     CALC_LIGNE_INFL, EFFET: influence lines by the Muller-Breslau principle
!
!     An effect Q is a linear function of the displacements U, Q = g.U, plus,
!     for an internal force, a local term of its own element. By Betti, the
!     effect of a unit force F(p) at the point p of the path is
!     g.K^-1 F(p) = a.F(p), a = K^-1 g: one solution per effect (the
!     deflected shape of Muller-Breslau). F(p) being the consistent nodal
!     forces of the force in its beam, a.F(p) is the displacement, along the
!     direction of the force, of the beam carrying the end displacements of a
!     and no span load, at p: exact anywhere (barre_module, Euler-Bernoulli or
!     Timoshenko prismatic beams, POU_D_E and POU_D_T).
!       - DEPL, component c of the node n: g = e(n, c) (Maxwell).
!       - REAC_NODA (K.u - F, as CALC_CHAMP): Q = K(n, c).u - F(n, c). With
!         g = K e(n, c) on the physical rows, Q = a.F(p) - e(n, c).F(p): the
!         line is d.v(p) with v = a - e(n, c) interpolated in the beams, that
!         is minus the deflected shape of a unit displacement of the support.
!       - EFGE, component k of the internal force of the beam e at its
!         abscissa xs: S(xs) = C.U(e) + S0(xs, p), C from the unloaded beam
!         with unit end displacements, S0 the internal force of the beam
!         clamped at both ends under the force at p, when p is in e. S0 jumps
!         by the force when p crosses the section: both limits are given, at
!         the same abscissa, the one on the side of the smaller abscissae
!         first; a force on a node goes into the clamps (S0 = 0).
!
!     CHARGE = TEMP, GRAD_Y, GRAD_Z: the moving load is a unit temperature (or
!     a unit gradient along the local axis y or z, zero on the axis) per unit
!     length at p, that is the free strain eps0 = alpha, or the free
!     curvatures theta_z' = -alpha, theta_y' = alpha. The work of its nodal
!     forces in a is S_a(p).eps0, S_a the internal forces of the unloaded
!     beam with the end displacements of a. For an internal force of the
!     same beam, the local term is that of the clamped beam: the elastic end
!     displacements are minus the free ones U0, S0(xs) = -C(xs).U0. The
!     effect of a temperature field T(x) is the integral of the line times T.
!
!     Table: ABSC (curvilinear abscissa of the path, sum of the chords) and
!     one column per effect, at the nodes, NB_POINT - 1 points inside each
!     beam of the path and the sections inside a beam.
!
! ----------------------------------------------------------------------
!
    integer(kind=8) :: ifm, niv, neq, neff, ie, nbret, iret, nbpt, ns, i, k, j, n
    integer(kind=8) :: lmatr, jrefa, ieq, nbmail, ino, nrow, kcmp, ipt
    real(kind=8) :: xl, tlen, qloc(3), cm(6, 12), dd(12), t
    character(len=8) :: model, mesh, k8b, nomma
    character(len=14) :: nume
    character(len=16) :: nomch, nomcmp, nomeff, charge
    character(len=19) :: raidfa, matpre, solveu, vcine
    real(kind=8), pointer :: vcin(:) => null()
    character(len=24) :: grp, grma, kval(2)
    complex(kind=8) :: cbid
    character(len=8), parameter :: cmpd(6) = (/'DX      ', 'DY      ', 'DZ      ', &
                                               'DRX     ', 'DRY     ', 'DRZ     '/)
    character(len=8), parameter :: cmpf(6) = (/'N       ', 'VY      ', 'VZ      ', &
                                               'MT      ', 'MFY     ', 'MFZ     '/)
    integer(kind=8), allocatable :: pno(:), pcel(:), enod(:, :), ntyp(:), nnod(:), ncmp(:)
    integer(kind=8), allocatable :: ecel(:), eqn(:, :), cnod(:, :)
    aster_logical, allocatable :: prev(:)
    real(kind=8), allocatable :: pabs(:), pgl(:, :, :), sol(:), wrk(:), exs(:), rv(:)
    real(kind=8), allocatable :: epgl(:, :, :), rowb(:), rowa(:), tpt(:)
    type(bar_section), allocatable :: secs(:), esec(:)
    character(len=16), allocatable :: nompar(:), nomeffs(:)
    character(len=3), allocatable :: typpar(:)
    integer(kind=8), pointer :: gnod(:) => null(), gmai(:) => null(), deeq(:) => null()
    integer(kind=8) :: vi(1)
    complex(kind=8) :: vc(1)
    character(len=8) :: vk(1)
!
    call infniv(ifm, niv)
    cbid = dcmplx(0.d0, 0.d0)
    k8b = ' '
    if (chmat .eq. ' ' .or. carael .eq. ' ') call utmess('F', 'LIGNEINFL_9')
    call dismoi('NOM_MAILLA', raide, 'MATR_ASSE', repk=mesh)
    call dismoi('NOM_NUME_DDL', raide, 'MATR_ASSE', repk=nume)
    call dismoi('NB_EQUA', raide, 'MATR_ASSE', repi=neq)
    call dismoi('NOM_MODELE', raide, 'MATR_ASSE', repk=model)
    call jeveuo(nume//'.NUME.DEEQ', 'L', vi=deeq)
    nbpt = 10
    call getvis(' ', 'NB_POINT', scal=nbpt, nbret=nbret)
    charge = 'FORCE'
    call getvtx(' ', 'CHARGE', scal=charge, nbret=nbret)
!
! - Path and its beams
!
    call bar_path(model, grno, pno, pcel, prev, pabs)
    ns = size(pcel)
    allocate (enod(2, ns), secs(ns), pgl(3, 3, ns))
    call bar_elem_data(model, carael, chmat, ns, pcel, enod, secs, pgl)
!
! - Effects
!
    call getfac('EFFET', neff)
    allocate (ntyp(neff), nnod(neff), ncmp(neff), ecel(neff), exs(neff), nomeffs(neff))
    allocate (esec(neff), epgl(3, 3, neff), cnod(2, neff), eqn(12, neff))
    allocate (sol(neq*neff), wrk(neq))
    sol(:) = 0.d0
    eqn(:, :) = 0
    call mtdscr(raide)
    call jeveuo(raide//'.&INT', 'L', lmatr)
    do ie = 1, neff
        call getvtx('EFFET', 'NOM', iocc=ie, scal=nomeff, nbret=nbret)
        call getvtx('EFFET', 'NOM_CHAM', iocc=ie, scal=nomch, nbret=nbret)
        call getvtx('EFFET', 'NOM_CMP', iocc=ie, scal=nomcmp, nbret=nbret)
        nomeffs(ie) = nomeff
        ecel(ie) = 0
        nnod(ie) = 0
        exs(ie) = 0.d0
        if (nomch .eq. 'EFGE') then
            ntyp(ie) = 3
            ncmp(ie) = 0
            do k = 1, 6
                if (nomcmp .eq. cmpf(k)) ncmp(ie) = k
            end do
            call getvtx('EFFET', 'GROUP_MA', iocc=ie, scal=grma, nbret=nbret)
            call jeexin(jexnom(mesh//'.GROUPEMA', grma), iret)
            nbmail = 0
            if (iret .ne. 0) call jelira(jexnom(mesh//'.GROUPEMA', grma), 'LONUTI', nbmail)
            if (nbmail .ne. 1) then
                kval(1) = grma
                kval(2) = nomeff
                call utmess('F', 'LIGNEINFL_11', nk=2, valk=kval)
            end if
            call jeveuo(jexnom(mesh//'.GROUPEMA', grma), 'L', vi=gmai)
            ecel(ie) = gmai(1)
            call bar_elem_data(model, carael, chmat, 1_8, ecel(ie:ie), cnod(:, ie:ie), &
                               esec(ie:ie), epgl(:, :, ie:ie))
            call getvtx('EFFET', 'GROUP_NO', iocc=ie, scal=grp, nbret=nbret)
            if (nbret .gt. 0) then
                ino = one_node(grp, nomeff)
                if (ino .eq. cnod(1, ie)) then
                    exs(ie) = 0.d0
                else if (ino .eq. cnod(2, ie)) then
                    exs(ie) = esec(ie)%l
                else
                    kval(1) = int_to_char8(ino)
                    kval(2) = int_to_char8(ecel(ie))
                    call utmess('F', 'LIGNEINFL_12', nk=2, valk=kval)
                end if
            else
                call getvr8('EFFET', 'ABSC', iocc=ie, scal=exs(ie), nbret=nbret)
                if (exs(ie) .gt. esec(ie)%l*(1.d0+1.d-12)) then
                    nomma = int_to_char8(ecel(ie))
                    call utmess('F', 'LIGNEINFL_13', sk=nomma, nr=2, valr=[exs(ie), &
                                                                           esec(ie)%l])
                end if
                exs(ie) = min(exs(ie), esec(ie)%l)
            end if
! --------- C: S(xs) for unit end displacements, local; g = R' C on the
!           equations of the two nodes
            call elem_lin(esec(ie), exs(ie), cm)
            do j = 1, 2
                do k = 1, 6
                    eqn(6*(j-1)+k, ie) = node_eq(cnod(j, ie), k)
                end do
            end do
            kcmp = ncmp(ie)
            do j = 1, 2
                dd(6*(j-1)+1:6*(j-1)+3) = matmul(transpose(epgl(:, :, ie)), &
                                                 cm(kcmp, 6*(j-1)+1:6*(j-1)+3))
                dd(6*(j-1)+4:6*(j-1)+6) = matmul(transpose(epgl(:, :, ie)), &
                                                 cm(kcmp, 6*(j-1)+4:6*(j-1)+6))
            end do
            do k = 1, 12
                sol(neq*(ie-1)+eqn(k, ie)) = sol(neq*(ie-1)+eqn(k, ie))+dd(k)
            end do
        else
            ntyp(ie) = 1
            if (nomch .eq. 'REAC_NODA') ntyp(ie) = 2
            ncmp(ie) = 0
            do k = 1, 6
                if (nomcmp .eq. cmpd(k)) ncmp(ie) = k
            end do
            call getvtx('EFFET', 'GROUP_NO', iocc=ie, scal=grp, nbret=nbret)
            nnod(ie) = one_node(grp, nomeff)
            ieq = node_eq(nnod(ie), ncmp(ie))
            if (ntyp(ie) .eq. 1) then
                sol(neq*(ie-1)+ieq) = 1.d0
            else
                wrk(:) = 0.d0
                wrk(ieq) = 1.d0
                call mrmult('ZERO', lmatr, wrk, sol(neq*(ie-1)+1), 1_8, .true._1)
                do i = 1, neq
                    if (deeq(2*i) .le. 0) sol(neq*(ie-1)+i) = 0.d0
                end do
            end if
        end if
    end do
!
! - Solutions a = K^-1 g (copy of the matrix, factorized once)
!
    solveu = '&&LINFMB.SOLVEUR'
    call cresol(solveu)
    raidfa = '&&LINFMB.RAIDFA'
    matpre = '&&LINFMB.MATPRE'
    call mtdefs(raidfa, raide, 'V', ' ')
    call mtcopy(raide, raidfa, iret)
    call mtdscr(raidfa)
    call jeveuo(raidfa(1:19)//'.REFA', 'E', jrefa)
    zk24(jrefa-1+7) = solveu
    call preres(solveu, 'V', iret, matpre, raidfa, nbret, -9999)
    if (iret .eq. 2) call utmess('F', 'ALGELINE4_37', sk=raide)
! - conditions eliminated by AFFE_CHAR_CINE: zero imposed values (a = 0
!   on these rows; a reaction there is the line of v = a - e(n, c))
    vcine = ' '
    call jeexin(raide(1:19)//'.CCID', iret)
    if (iret .ne. 0) then
        vcine = '&&LINFMB.VCINE'
        call vtcrem(vcine, raide, 'V', 'R')
        call jeveuo(vcine//'.VALE', 'E', vr=vcin)
        vcin(:) = 0.d0
    end if
    call resoud(raidfa, matpre, solveu, vcine, neff, ' ', ' ', ' ', sol, [cbid], ' ', &
                .true._1, 0_8, iret)
    if (vcine .ne. ' ') call detrsd('CHAMP', vcine)
    do ie = 1, neff
! ----- reaction: v = a - e(n, c)
        if (ntyp(ie) .eq. 2) then
            ieq = node_eq(nnod(ie), ncmp(ie))
            sol(neq*(ie-1)+ieq) = sol(neq*(ie-1)+ieq)-1.d0
        end if
    end do
!
! - Table
!
    allocate (nompar(neff+1), typpar(neff+1), rv(neff+1), rowb(neff), rowa(neff))
    nompar(1) = 'ABSC'
    typpar(:) = 'R'
    nompar(2:neff+1) = nomeffs(:)
    call tbcrsd(resu, 'G')
    call tbajpa(resu, neff+1, nompar, typpar)
    vi(1) = 0
    vc(1) = cbid
    vk(1) = ' '
    nrow = 0
    allocate (tpt(nbpt+1+neff))
    do i = 1, ns
        tlen = secs(i)%l
! ----- the first node, then the points inside the beam (path order, t in
!       ]0, 1[, sections inside the beam included), then its last node
        if (i .eq. 1) then
            do ie = 1, neff
                call node_values(ie, 1_8, rowb(ie), rowa(ie))
            end do
            call add_rows(pabs(1))
        end if
        n = 0
        do ipt = 1, nbpt-1
            n = n+1
            tpt(n) = dble(ipt)/dble(nbpt)
        end do
        do ie = 1, neff
            if (ntyp(ie) .ne. 3 .or. ecel(ie) .ne. pcel(i)) cycle
            t = exs(ie)/tlen
            if (prev(i)) t = 1.d0-t
            if (t .le. 1.d-10 .or. t .ge. 1.d0-1.d-10) cycle
            n = n+1
            tpt(n) = t
        end do
        call sort_t(n, tpt)
        do ipt = 1, n
            if (ipt .gt. 1) then
                if (tpt(ipt)-tpt(ipt-1) .le. 1.d-12) cycle
            end if
            t = tpt(ipt)
            xl = t*tlen
            if (prev(i)) xl = (1.d0-t)*tlen
            do ie = 1, neff
                call inside_values(ie, i, xl, rowb(ie), rowa(ie))
            end do
            call add_rows(pabs(i)+t*(pabs(i+1)-pabs(i)))
        end do
        do ie = 1, neff
            call node_values(ie, i+1, rowb(ie), rowa(ie))
        end do
        call add_rows(pabs(i+1))
    end do
    call utmess('I', 'LIGNEINFL_14', ni=2, vali=[neff, nrow], sk=grno)
!
    call jedetr(raidfa)
    call jedetr(matpre)
    deallocate (pno, pcel, prev, pabs, enod, secs, pgl, ntyp, nnod, ncmp, ecel, exs, nomeffs)
    deallocate (esec, epgl, cnod, eqn, sol, wrk, nompar, typpar, rv, rowb, rowa, tpt)
!
contains
!
! The single node of a group
    function one_node(grp0, nomef) result(no)
        character(len=24), intent(in) :: grp0
        character(len=16), intent(in) :: nomef
        integer(kind=8) :: no, nb0, ir
        character(len=24) :: kv(2)
        call jeexin(jexnom(mesh//'.GROUPENO', grp0), ir)
        nb0 = 0
        if (ir .ne. 0) call jelira(jexnom(mesh//'.GROUPENO', grp0), 'LONUTI', nb0)
        if (nb0 .ne. 1) then
            kv(1) = grp0
            kv(2) = nomef
            call utmess('F', 'LIGNEINFL_10', nk=2, valk=kv)
        end if
        call jeveuo(jexnom(mesh//'.GROUPENO', grp0), 'L', vi=gnod)
        no = gnod(1)
    end function one_node
!
! Equation of the component k (DX .. DRZ) of the node no
    function node_eq(no, k) result(iq0)
        integer(kind=8), intent(in) :: no, k
        integer(kind=8) :: iq0, nun
        character(len=8) :: nn
        character(len=24) :: kv(2)
        nn = int_to_char8(no)
        call posddl('NUME_DDL', nume, nn, cmpd(k), nun, iq0)
        if (iq0 .eq. 0) then
            kv(1) = nn
            kv(2) = cmpd(k)
            call utmess('F', 'LIGNEINFL_6', nk=2, valk=kv)
        end if
    end function node_eq
!
! Internal forces at xs of the unloaded beam for the 12 unit end
! displacements (local axes)
    subroutine elem_lin(sec, xs0, c)
        type(bar_section), intent(in) :: sec
        real(kind=8), intent(in) :: xs0
        real(kind=8), intent(out) :: c(6, 12)
        real(kind=8) :: e1(6), e2(6), ff(6), ss(6), dd0(6)
        integer(kind=8) :: jj, ie0
        integer(kind=8) :: idum(1)
        real(kind=8) :: rdum(3, 1), xdum(1)
        idum = 0
        rdum = 0.d0
        xdum = 0.d0
        do jj = 1, 12
            e1 = 0.d0
            e2 = 0.d0
            if (jj .le. 6) then
                e1(jj) = 1.d0
            else
                e2(jj-6) = 1.d0
            end if
            call bar_end_force(sec, e1, e2, ff, ie0)
            call bar_state(sec, 0_8, idum, idum, xdum, xdum, rdum, ff, e1, xs0, ss, dd0)
            c(:, jj) = ss
        end do
    end subroutine elem_lin
!
! End displacements, in the local axes of the beam i0 of the path, of the
! solution of the effect ie0
    subroutine end_disp(ie0, i0, ua, ub)
        integer(kind=8), intent(in) :: ie0, i0
        real(kind=8), intent(out) :: ua(6), ub(6)
        ua(1:3) = matmul(pgl(:, :, i0), nodal(ie0, enod(1, i0), 1_8))
        ua(4:6) = matmul(pgl(:, :, i0), nodal(ie0, enod(1, i0), 4_8))
        ub(1:3) = matmul(pgl(:, :, i0), nodal(ie0, enod(2, i0), 1_8))
        ub(4:6) = matmul(pgl(:, :, i0), nodal(ie0, enod(2, i0), 4_8))
    end subroutine end_disp
!
! Deflected shape of the effect ie0 at the local abscissa x of the beam i0
! of the path, along the direction of the force
    function deflect(ie0, i0, x) result(w)
        integer(kind=8), intent(in) :: ie0, i0
        real(kind=8), intent(in) :: x
        real(kind=8) :: w
        real(kind=8) :: ua(6), ub(6), ff(6), ss(6), dd0(6)
        integer(kind=8) :: ier0, idum(1)
        real(kind=8) :: rdum(3, 1), xdum(1)
        idum = 0
        rdum = 0.d0
        xdum = 0.d0
        call end_disp(ie0, i0, ua, ub)
        call bar_end_force(secs(i0), ua, ub, ff, ier0)
        call bar_state(secs(i0), 0_8, idum, idum, xdum, xdum, rdum, ff, ua, x, ss, dd0)
        w = dot_product(dire, matmul(transpose(pgl(:, :, i0)), dd0(1:3)))
    end function deflect
!
! Effect ie0 of a unit temperature or gradient per unit length at the local
! abscissa x of the beam i0
    function thermal(ie0, i0, x) result(w)
        integer(kind=8), intent(in) :: ie0, i0
        real(kind=8), intent(in) :: x
        real(kind=8) :: w
        real(kind=8) :: ua(6), ub(6), ff(6), ss(6), dd0(6), eps0(6), cc(6, 12), arm
        integer(kind=8) :: ier0, idum(1)
        real(kind=8) :: rdum(3, 1), xdum(1)
        idum = 0
        rdum = 0.d0
        xdum = 0.d0
        eps0 = 0.d0
        if (charge .eq. 'TEMP') eps0(1) = secs(i0)%alpha
        if (charge .eq. 'GRAD_Z') eps0(5) = secs(i0)%alpha
        if (charge .eq. 'GRAD_Y') eps0(6) = -secs(i0)%alpha
        call end_disp(ie0, i0, ua, ub)
        call bar_end_force(secs(i0), ua, ub, ff, ier0)
        call bar_state(secs(i0), 0_8, idum, idum, xdum, xdum, rdum, ff, ua, x, ss, dd0)
        w = dot_product(ss, eps0)
        if (ntyp(ie0) .ne. 3 .or. ecel(ie0) .ne. pcel(i0)) return
! ----- free displacements of the end 2, the end 1 being fixed
        arm = secs(i0)%l-x
        ub = eps0
        ub(2) = eps0(6)*arm
        ub(3) = -eps0(5)*arm
        call elem_lin(secs(i0), exs(ie0), cc)
        w = w-dot_product(cc(ncmp(ie0), 7:12), ub)
    end function thermal
!
! Effect ie0 of the force at the local abscissa x inside the beam i0: values
! for the force on the side of the smaller (vb) and larger (va) abscissae of
! the path, different only on the section of an internal force
    subroutine inside_values(ie0, i0, x, vb, va)
        integer(kind=8), intent(in) :: ie0, i0
        real(kind=8), intent(in) :: x
        real(kind=8), intent(out) :: vb, va
        real(kind=8) :: ss(6), sr, sl, w
        integer(kind=8) :: ier0
        if (charge .ne. 'FORCE') then
            vb = thermal(ie0, i0, x)
            va = vb
            return
        end if
        w = deflect(ie0, i0, x)
        vb = w
        va = w
        if (ntyp(ie0) .ne. 3 .or. ecel(ie0) .ne. pcel(i0)) return
        qloc = matmul(pgl(:, :, i0), dire)
        call bar_clamped(secs(i0), x, qloc, exs(ie0), ss, ier0)
        sr = ss(ncmp(ie0))
        if (abs(x-exs(ie0)) .gt. 1.d-10*secs(i0)%l) then
            vb = w+sr
            va = vb
            return
        end if
! ----- on the section: sr for the force beyond it (larger local abscissae),
!       sl = sr - q for the force before it
        sl = sr
        if (ncmp(ie0) .le. 3) sl = sr-qloc(ncmp(ie0))
        if (prev(i0)) then
            vb = w+sr
            va = w+sl
        else
            vb = w+sl
            va = w+sr
        end if
    end subroutine inside_values
!
! Effect ie0 of the force on the node k0 of the path (sum over nothing: the
! force goes into the clamps of the beams), and its limits from the beam
! before (vb) and after (va) the node: they differ by the force when the
! section of an internal force is on that node of one of these beams
    subroutine node_values(ie0, k0, vb, va)
        integer(kind=8), intent(in) :: ie0, k0
        real(kind=8), intent(out) :: vb, va
        real(kind=8) :: w
        if (charge .ne. 'FORCE') then
            if (k0 .gt. 1) vb = thermal(ie0, k0-1, end_x(k0-1, .false.))
            if (k0 .le. ns) va = thermal(ie0, k0, end_x(k0, .true.))
            if (k0 .eq. 1) vb = va
            if (k0 .gt. ns) va = vb
            return
        end if
        if (k0 .gt. 1) then
            w = deflect(ie0, k0-1, end_x(k0-1, .false.))
        else
            w = deflect(ie0, 1_8, end_x(1_8, .true.))
        end if
        vb = w
        va = w
        if (k0 .gt. 1) vb = w+end_jump(ie0, k0-1, .false.)
        if (k0 .le. ns) va = w+end_jump(ie0, k0, .true.)
    end subroutine node_values
!
! Local abscissa of the first (lfirst) or last node of the beam i0 in the
! path order
    function end_x(i0, lfirst) result(x)
        integer(kind=8), intent(in) :: i0
        logical, intent(in) :: lfirst
        real(kind=8) :: x
        x = 0.d0
        if (lfirst .eqv. prev(i0)) x = secs(i0)%l
    end function end_x
!
! Limit of the local term of the internal force ie0 for the force inside the
! beam i0 tending to its first (lfirst) or last node in the path order:
! zero unless the section is on that node, then the force itself (+q at the
! local origin, -q at the local end, components N, VY, VZ)
    function end_jump(ie0, i0, lfirst) result(v)
        integer(kind=8), intent(in) :: ie0, i0
        logical, intent(in) :: lfirst
        real(kind=8) :: v, x, ll
        v = 0.d0
        if (ntyp(ie0) .ne. 3 .or. ecel(ie0) .ne. pcel(i0)) return
        if (ncmp(ie0) .gt. 3) return
        ll = secs(i0)%l
        x = end_x(i0, lfirst)
        if (abs(x-exs(ie0)) .gt. 1.d-10*ll) return
        qloc = matmul(pgl(:, :, i0), dire)
        if (x .le. 1.d-10*ll) then
            v = qloc(ncmp(ie0))
        else
            v = -qloc(ncmp(ie0))
        end if
    end function end_jump
!
! Rows of the table at the abscissa ab: two when the limits differ
    subroutine add_rows(ab)
        real(kind=8), intent(in) :: ab
        rv(1) = ab
        if (maxval(abs(rowa-rowb)) .gt. 1.d-12*max(1.d0, maxval(abs(rowa)))) then
            rv(2:neff+1) = rowb
            call tbajli(resu, neff+1, nompar, vi, rv, vc, vk, 0_8)
            nrow = nrow+1
        end if
        rv(2:neff+1) = rowa
        call tbajli(resu, neff+1, nompar, vi, rv, vc, vk, 0_8)
        nrow = nrow+1
        if (niv .ge. 2) write (ifm, '(A,ES14.6,40ES14.6)') 'CALC_LIGNE_INFL EFFET', ab, &
            rowb(:), rowa(:)
    end subroutine add_rows
!
! Translations (k0 = 1) or rotations (k0 = 4) of the node no in the
! solution of the effect ie0
    function nodal(ie0, no, k0) result(w)
        integer(kind=8), intent(in) :: ie0, no, k0
        real(kind=8) :: w(3)
        integer(kind=8) :: kk
        do kk = 1, 3
            w(kk) = sol(neq*(ie0-1)+node_eq(no, k0+kk-1))
        end do
    end function nodal
!
    subroutine sort_t(n0, v)
        integer(kind=8), intent(in) :: n0
        real(kind=8), intent(inout) :: v(n0)
        integer(kind=8) :: ii, jj
        real(kind=8) :: w0
        do ii = 2, n0
            w0 = v(ii)
            jj = ii-1
            do while (jj .ge. 1)
                if (v(jj) .le. w0) exit
                v(jj+1) = v(jj)
                jj = jj-1
            end do
            v(jj+1) = w0
        end do
    end subroutine sort_t
!
end subroutine linfmb
