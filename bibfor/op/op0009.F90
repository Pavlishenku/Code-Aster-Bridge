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

subroutine op0009()
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_REGLAGE
!
!     Linear tuning by influence matrix: the factors x_j of unit actions
!     (one static result per unknown: unit prestress of a stay or a hanger,
!     unit imposed displacement, unit load...) that bring chosen nodal
!     results to targets. By linear superposition
!
!         r_i(x) = b_i + sum_j A_ij x_j
!
!     b_i read in the base results (summed), column j of the influence
!     matrix A read in the result of unknown j. A target is a component of
!     a nodal field at a node (GROUP_NO) or of an element field at a point
!     and sub-point of an element (GROUP_MA, POINT: Gauss point for ELGA,
!     element node for ELNO). Targets are equalities
!     (TYPE='EGAL'), weighted least-squares terms ('MOINDRE_CARRE') or
!     inequalities ('INFERIEUR': r_i <= t_i, 'SUPERIEUR': r_i >= t_i);
!     unknowns may carry a cost COUT x_j**2 and bounds VALE_MIN, VALE_MAX.
!     The convex quadratic programme
!
!         min sum_fit w_i (r_i(x) - t_i)**2 + sum_j c_j x_j**2
!         s.t. r_i(x) = t_i on the equal targets, C x <= d (inequalities)
!
!     The minimum under the equalities is the solution of their KKT system
!     (Gauss elimination with partial pivoting after Ruiz equilibration);
!     with only equal targets and no cost the system must be square, and a
!     singular system (dependent targets, undetermined unknowns) is an
!     error, never a silent minimum-norm choice. The inequalities are then
!     taken by the dual active-set method of Goldfarb and Idnani (Math.
!     Programming 27, 1983): from that minimum, each violated inequality is
!     added by full or partial steps that keep the multipliers of the
!     active inequalities nonnegative, dropping those that reach zero; the
!     equalities stay active with free multipliers. The Hessian is made
!     positive definite by the augmented term rho |E x - e|**2, which is zero
!     on the feasible set and leaves the solution unchanged. The method
!     ends feasible with nonnegative multipliers: the KKT conditions of a
!     convex problem, the point is its global minimum. A violated
!     inequality that no step can satisfy means incompatible constraints.
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/celces.h"
#include "asterfort/cesexi.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/getvid.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/infniv.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jedema.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jemarq.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/posddl.h"
#include "asterfort/rsexch.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/utmess.h"
!
    integer(kind=8), parameter :: nbpara = 7
    character(len=16), parameter :: nompar(nbpara) = (/ &
                                    'ENTITE          ', 'NOM             ', &
                                    'FACTEUR         ', 'VALE_BASE       ', &
                                    'VALE_CIBLE      ', 'VALE_ATTEINTE   ', &
                                    'CONTRAINTE      '/)
    character(len=3), parameter :: typpar(nbpara) = (/'K8 ', 'K24', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'K8 '/)
    character(len=24) :: vk(3)
    integer(kind=8) :: ifm, niv, nbret, nbase, nunk, ntar, neq, nfit, nk, i, j, k, ib
    integer(kind=8) :: iord, ie, ifi, iorf, nref
    real(kind=8) :: v, vref, pas
    real(kind=8), allocatable :: a(:, :), b(:), t(:), wgt(:), cost(:), x(:)
    real(kind=8), allocatable :: cmat(:, :), dvec(:), lam(:), vmin(:), vmax(:)
    integer(kind=8), allocatable :: ttype(:), ckind(:), cref(:), act(:)
    aster_logical, allocatable :: hasmin(:), hasmax(:)
    integer(kind=8) :: ncon, nact, iter, ic
    character(len=24), allocatable :: nomunk(:), nomtar(:)
    character(len=8) :: resu, res, rref, k8typ
    character(len=16) :: concep, k16bid, typ
    character(len=16) :: putinc(4), putcib(6)
    real(kind=8) :: vr(4)
    integer(kind=8) :: vi(1)
    complex(kind=8) :: vc(1)
    aster_logical :: square
!
    call jemarq()
    call infmaj()
    call infniv(ifm, niv)
    call getres(resu, concep, k16bid)
    call getfac('BASE', nbase)
    call getfac('INCONNUE', nunk)
    call getfac('CIBLE', ntar)
    allocate (a(ntar, nunk), b(ntar), t(ntar), wgt(ntar), ttype(ntar), cost(nunk), x(nunk))
    allocate (vmin(nunk), vmax(nunk), hasmin(nunk), hasmax(nunk))
    allocate (nomunk(nunk), nomtar(ntar))
!
! - targets
    neq = 0
    nfit = 0
    do i = 1, ntar
        call getvr8('CIBLE', 'VALE', iocc=i, scal=t(i), nbret=nbret)
        call getvtx('CIBLE', 'TYPE', iocc=i, scal=typ, nbret=nbret)
        call getvr8('CIBLE', 'POIDS', iocc=i, scal=wgt(i), nbret=nbret)
        call getvtx('CIBLE', 'NOM', iocc=i, scal=nomtar(i), nbret=nbret)
        if (nbret .eq. 0) write (nomtar(i), '(A,I0)') 'CIBLE_', i
        if (typ .eq. 'EGAL') then
            ttype(i) = 1
            neq = neq+1
        else if (typ .eq. 'MOINDRE_CARRE') then
            ttype(i) = 2
            nfit = nfit+1
        else if (typ .eq. 'INFERIEUR') then
            ttype(i) = 3
        else
            ttype(i) = 4
        end if
        b(i) = 0.d0
        do ib = 1, nbase
            call getvid('BASE', 'RESULTAT', iocc=ib, scal=res, nbret=nbret)
            call getvis('BASE', 'NUME_ORDRE', iocc=ib, scal=iord, nbret=nbret)
            call read_value(res, iord, i, v)
            b(i) = b(i)+v
        end do
    end do
!
! - unknowns: columns of the influence matrix
    do j = 1, nunk
        call getvid('INCONNUE', 'RESULTAT', iocc=j, scal=res, nbret=nbret)
        call getvis('INCONNUE', 'NUME_ORDRE', iocc=j, scal=iord, nbret=nbret)
        call getvr8('INCONNUE', 'COUT', iocc=j, scal=cost(j), nbret=nbret)
        call getvtx('INCONNUE', 'NOM', iocc=j, scal=nomunk(j), nbret=nbret)
        if (nbret .eq. 0) nomunk(j) = res
        call getvr8('INCONNUE', 'VALE_MIN', iocc=j, scal=vmin(j), nbret=nbret)
        hasmin(j) = nbret .gt. 0
        call getvr8('INCONNUE', 'VALE_MAX', iocc=j, scal=vmax(j), nbret=nbret)
        hasmax(j) = nbret .gt. 0
        if (hasmin(j) .and. hasmax(j)) then
            if (vmin(j) .gt. vmax(j)) call utmess('F', 'REGLAGE_10', sk=nomunk(j))
        end if
! ----- optional difference quotient (R - R_refe)/PAS: tangent column of a
!       nonlinear response, the reference being the current state
        call getvid('INCONNUE', 'RESU_REFE', iocc=j, scal=rref, nbret=nref)
        call getvis('INCONNUE', 'NUME_ORDRE_REFE', iocc=j, scal=iorf, nbret=nbret)
        call getvr8('INCONNUE', 'PAS', iocc=j, scal=pas, nbret=nbret)
        if (pas .eq. 0.d0) call utmess('F', 'REGLAGE_9')
        do i = 1, ntar
            call read_value(res, iord, i, v)
            if (nref .gt. 0) then
                call read_value(rref, iorf, i, vref)
                v = v-vref
            end if
            a(i, j) = v/pas
        end do
    end do
!
! - inequalities C x <= d: inequality targets, then bounds of the unknowns
    ncon = count(ttype .ge. 3)+count(hasmin)+count(hasmax)
    allocate (cmat(max(ncon, 1_8), nunk), dvec(max(ncon, 1_8)), ckind(max(ncon, 1_8)))
    allocate (cref(max(ncon, 1_8)), act(max(ncon, 1_8)), lam(max(ncon, 1_8)))
    cmat = 0.d0
    ic = 0
    do i = 1, ntar
        if (ttype(i) .eq. 3) then
            ic = ic+1
            cmat(ic, :) = a(i, :)
            dvec(ic) = t(i)-b(i)
        else if (ttype(i) .eq. 4) then
            ic = ic+1
            cmat(ic, :) = -a(i, :)
            dvec(ic) = b(i)-t(i)
        end if
        if (ttype(i) .ge. 3) then
            ckind(ic) = 1
            cref(ic) = i
        end if
    end do
    do j = 1, nunk
        if (hasmax(j)) then
            ic = ic+1
            cmat(ic, j) = 1.d0
            dvec(ic) = vmax(j)
            ckind(ic) = 2
            cref(ic) = j
        end if
        if (hasmin(j)) then
            ic = ic+1
            cmat(ic, j) = -1.d0
            dvec(ic) = -vmin(j)
            ckind(ic) = 3
            cref(ic) = j
        end if
    end do
!
! - with only equal targets and no cost, the equalities fix the unknowns
    square = nfit .eq. 0 .and. all(cost .eq. 0.d0)
    if (square .and. neq .ne. nunk) call utmess('F', 'REGLAGE_3', ni=2, vali=(/neq, nunk/))
!
! - initial point: minimum under the equalities (KKT system)
    call kkt_solve(0_8, act, x, lam, ifi)
    if (ifi .ne. 0) call utmess('F', 'REGLAGE_4')
    nact = 0
    if (ncon .gt. 0) call dual_active_set(x, nact, act, lam, iter)
    if (niv .ge. 2) then
        write (ifm, '(A,I0,A,I0)') 'CALC_REGLAGE iterations ', iter, ', active ', nact
    end if
!
! - table
    call tbcrsd(resu, 'G')
    call tbajpa(resu, nbpara, nompar, typpar)
    putinc = (/nompar(1), nompar(2), nompar(3), nompar(7)/)
    putcib = (/nompar(1), nompar(2), nompar(4), nompar(5), nompar(6), nompar(7)/)
    do j = 1, nunk
        vk(1) = 'INCONNUE'
        vk(2) = nomunk(j)
        vk(3) = ' '
        do k = 1, nact
            if (ckind(act(k)) .eq. 2 .and. cref(act(k)) .eq. j) vk(3) = 'MAX'
            if (ckind(act(k)) .eq. 3 .and. cref(act(k)) .eq. j) vk(3) = 'MIN'
        end do
        vr(1) = x(j)
        call tbajli(resu, 4_8, putinc, vi, vr, vc, vk, 0_8)
        if (niv .ge. 1) write (ifm, '(A,1X,A,ES20.12)') 'CALC_REGLAGE', nomunk(j), x(j)
    end do
    do i = 1, ntar
        vk(1) = 'CIBLE'
        vk(2) = nomtar(i)
        vk(3) = ' '
        do k = 1, nact
            if (ckind(act(k)) .eq. 1 .and. cref(act(k)) .eq. i) vk(3) = 'ACTIVE'
        end do
        vr(1) = b(i)
        vr(2) = t(i)
        vr(3) = b(i)+dot_product(a(i, :), x)
        call tbajli(resu, 6_8, putcib, vi, vr, vc, vk, 0_8)
    end do
    deallocate (a, b, t, wgt, ttype, cost, x, nomunk, nomtar, vmin, vmax, hasmin, hasmax)
    deallocate (cmat, dvec, ckind, cref, act, lam)
    call jedema()
!
contains
!
    subroutine read_value(rsd, nord, itar, val)
! Value of the target itar (CIBLE occurrence) in the result rsd, order nord.
        character(len=8), intent(in) :: rsd
        integer(kind=8), intent(in) :: nord, itar
        real(kind=8), intent(out) :: val
        character(len=16) :: nomcha
        character(len=8) :: cmp, mesh, nomno
        character(len=24) :: grno, grma
        character(len=19) :: cham, ces
        integer(kind=8) :: icode, nbno, nuno, nuddl, iret, nma, ipt, ispt, icmp, iad, jcesd
        integer(kind=8) :: jcesl, ic
        integer(kind=8), pointer :: grp(:) => null()
        real(kind=8), pointer :: vale(:) => null()
        character(len=8), pointer :: cesc(:) => null()
        call getvtx('CIBLE', 'NOM_CHAM', iocc=itar, scal=nomcha, nbret=iret)
        call getvtx('CIBLE', 'NOM_CMP', iocc=itar, scal=cmp, nbret=iret)
        call getvtx('CIBLE', 'GROUP_NO', iocc=itar, scal=grno, nbret=nbno)
        call getvtx('CIBLE', 'GROUP_MA', iocc=itar, scal=grma, nbret=nma)
        if ((nomcha(1:4) .eq. 'DEPL' .or. nomcha(1:4) .eq. 'REAC' .or. &
             nomcha(1:4) .eq. 'FORC') .neqv. (nbno .eq. 1)) call utmess('F', 'REGLAGE_6', &
                                                                        sk=nomcha)
        call rsexch(' ', rsd, nomcha, nord, cham, icode)
        if (icode .ne. 0) call utmess('F', 'REGLAGE_1', nk=2, valk=(/rsd//'        ', nomcha/), &
                                      si=nord)
        if (nma .eq. 1) then
! element field: one element, point POINT, sub-point SOUS_POINT
            call getvis('CIBLE', 'POINT', iocc=itar, scal=ipt, nbret=iret)
            call getvis('CIBLE', 'SOUS_POINT', iocc=itar, scal=ispt, nbret=iret)
            call dismoi('NOM_MAILLA', cham, 'CHAM_ELEM', repk=mesh)
            call jeexin(jexnom(mesh//'.GROUPEMA', grma), iret)
            if (iret .eq. 0) call utmess('F', 'REGLAGE_7', sk=grma)
            call jelira(jexnom(mesh//'.GROUPEMA', grma), 'LONUTI', nbno)
            if (nbno .ne. 1) call utmess('F', 'REGLAGE_7', sk=grma)
            call jeveuo(jexnom(mesh//'.GROUPEMA', grma), 'L', vi=grp)
            ces = '&&OP0009.CES'
            call celces(cham, 'V', ces)
            call jeveuo(ces//'.CESD', 'L', jcesd)
            call jeveuo(ces//'.CESL', 'L', jcesl)
            call jeveuo(ces//'.CESC', 'L', vk8=cesc)
            call jeveuo(ces//'.CESV', 'L', vr=vale)
            icmp = 0
            do ic = 1, size(cesc)
                if (cesc(ic) .eq. cmp) icmp = ic
            end do
            iad = 0
            if (icmp .gt. 0) call cesexi('C', jcesd, jcesl, grp(1), ipt, ispt, icmp, iad)
            if (iad .le. 0) call utmess('F', 'REGLAGE_8', nk=2, valk=(/grma(1:16), &
                                                                       cmp//'        '/))
            val = vale(iad)
            call detrsd('CHAM_ELEM_S', ces)
            return
        end if
        call dismoi('NOM_MAILLA', cham, 'CHAM_NO', repk=mesh)
        call jeexin(jexnom(mesh//'.GROUPENO', grno), iret)
        if (iret .eq. 0) call utmess('F', 'REGLAGE_2', sk=grno)
        call jelira(jexnom(mesh//'.GROUPENO', grno), 'LONUTI', nbno)
        if (nbno .ne. 1) call utmess('F', 'REGLAGE_2', sk=grno)
        call jeveuo(jexnom(mesh//'.GROUPENO', grno), 'L', vi=grp)
        nuno = grp(1)
        nomno = int_to_char8(nuno)
        call posddl('CHAM_NO', cham, nomno, cmp, nuno, nuddl)
        if (nuddl .eq. 0) call utmess('F', 'REGLAGE_5', nk=2, valk=(/grno(1:16), cmp//'        '/))
        call jeveuo(cham//'.VALE', 'L', vr=vale)
        val = vale(nuddl)
    end subroutine read_value
!
    subroutine kkt_solve(na, ia, xs, la, ier)
! KKT system of the equalities and of the inequalities ia(1:na) of the
! working set, taken as equalities:
!     [H   E'  Ca'] [x  ]   [g ]     H = 2 (F'WF + C), g = 2 F'W (t - b)
!     [E   0   0  ] [mu ] = [e ]
!     [Ca  0   0  ] [lam]   [da]
! la(1:na): multipliers of the working set (>= 0 at the optimum).
        integer(kind=8), intent(in) :: na, ia(*)
        real(kind=8), intent(out) :: xs(nunk), la(*)
        integer(kind=8), intent(out) :: ier
        real(kind=8), allocatable :: kk(:, :), rr(:), ds(:), di(:)
        integer(kind=8) :: n, ii, jj, kq, ie2, it
        real(kind=8) :: vv
        n = nunk+neq+na
        allocate (kk(n, n), rr(n), ds(n), di(n))
        kk = 0.d0
        rr = 0.d0
        do jj = 1, nunk
            kk(jj, jj) = 2.d0*cost(jj)
        end do
        ie2 = 0
        do ii = 1, ntar
            if (ttype(ii) .eq. 2) then
                do jj = 1, nunk
                    do kq = 1, nunk
                        kk(jj, kq) = kk(jj, kq)+2.d0*wgt(ii)*a(ii, jj)*a(ii, kq)
                    end do
                    rr(jj) = rr(jj)+2.d0*wgt(ii)*a(ii, jj)*(t(ii)-b(ii))
                end do
            else if (ttype(ii) .eq. 1) then
                ie2 = ie2+1
                kk(nunk+ie2, 1:nunk) = a(ii, :)
                kk(1:nunk, nunk+ie2) = a(ii, :)
                rr(nunk+ie2) = t(ii)-b(ii)
            end if
        end do
        do ii = 1, na
            kk(nunk+neq+ii, 1:nunk) = cmat(ia(ii), :)
            kk(1:nunk, nunk+neq+ii) = cmat(ia(ii), :)
            rr(nunk+neq+ii) = dvec(ia(ii))
        end do
        if (niv .ge. 2) then
            do ii = 1, n
                write (ifm, '(A,20(1X,ES12.4))') 'CALC_REGLAGE KKT', kk(ii, :), rr(ii)
            end do
        end if
! symmetric equilibration (Ruiz): the blocks of the KKT matrix have
! unrelated scales (influence coefficients, costs, weights); the pivot
! test is then relative to an O(1) matrix
        ds = 1.d0
        ier = 0
        do it = 1, 20
            do ii = 1, n
                vv = maxval(abs(kk(ii, :)))
                if (vv .eq. 0.d0) then
                    ier = 1
                    deallocate (kk, rr, ds, di)
                    return
                end if
                di(ii) = 1.d0/sqrt(vv)
            end do
            do jj = 1, n
                kk(:, jj) = kk(:, jj)*di*di(jj)
            end do
            ds = ds*di
        end do
        rr = rr*ds
        call gauss_solve(n, kk, rr, ier)
        if (ier .eq. 0) then
            xs = rr(1:nunk)*ds(1:nunk)
            do ii = 1, na
                la(ii) = rr(nunk+neq+ii)*ds(nunk+neq+ii)
            end do
        end if
        deallocate (kk, rr, ds, di)
    end subroutine kkt_solve
!
    subroutine dual_active_set(xs, na, ia, ua, nit)
! Goldfarb-Idnani dual method for min 1/2 x'Gx - g'x under N'x >= s:
! the inequalities C x <= d give the normals -C (normalised), the
! equalities E x = e stay active with free multipliers. G = H + 2 rho E'E
! (augmented, unchanged on the feasible set); the start point, minimum
! under the equalities, carries g. Unknowns scaled by diag(G)**(-1/2);
! ua holds the multipliers of the scaled, normalised inequalities.
        real(kind=8), intent(inout) :: xs(nunk)
        integer(kind=8), intent(out) :: na, ia(*), nit
        real(kind=8), intent(out) :: ua(*)
        real(kind=8), allocatable :: gm(:, :), gi(:, :), emat(:, :), evec(:), dg(:)
        real(kind=8), allocatable :: nn(:, :), u(:), sm(:, :), z(:), r(:), np(:)
        integer(kind=8), allocatable :: aid(:)
        integer(kind=8) :: n, q, ii, jj, kq, ie2, ip, il, itmax, ier2
        real(kind=8) :: rho, vv, sp, t1, t2, tt, up, cn, zn, worst
        aster_logical :: eqa
        n = nunk
        allocate (gm(n, n), gi(n, n), emat(max(neq, 1_8), n), evec(max(neq, 1_8)), dg(n))
        allocate (nn(n, n+ncon+neq), u(n+ncon+neq), aid(n+ncon+neq))
        allocate (z(n), r(n+ncon+neq), np(n))
! Hessian (the start point carries the linear term)
        gm = 0.d0
        do jj = 1, n
            gm(jj, jj) = 2.d0*cost(jj)
        end do
        ie2 = 0
        do ii = 1, ntar
            if (ttype(ii) .eq. 2) then
                do jj = 1, n
                    do kq = 1, n
                        gm(jj, kq) = gm(jj, kq)+2.d0*wgt(ii)*a(ii, jj)*a(ii, kq)
                    end do
                end do
            else if (ttype(ii) .eq. 1) then
                ie2 = ie2+1
                emat(ie2, :) = a(ii, :)
                evec(ie2) = t(ii)-b(ii)
            end if
        end do
        if (neq .gt. 0) then
            vv = 0.d0
            do jj = 1, n
                vv = max(vv, dot_product(emat(1:neq, jj), emat(1:neq, jj)))
            end do
            rho = max(maxval(abs(gm)), 1.d-300)/max(vv, 1.d-300)
            if (maxval(abs(gm)) .eq. 0.d0) rho = 1.d0/max(vv, 1.d-300)
            do jj = 1, n
                do kq = 1, n
                    gm(jj, kq) = gm(jj, kq)+2.d0*rho*dot_product(emat(1:neq, jj), emat(1:neq, kq))
                end do
            end do
        end if
! scaling x = D y, D = diag(G)^(-1/2)
        do jj = 1, n
            if (gm(jj, jj) .le. 0.d0) call utmess('F', 'REGLAGE_4')
            dg(jj) = 1.d0/sqrt(gm(jj, jj))
        end do
        do jj = 1, n
            gm(:, jj) = gm(:, jj)*dg*dg(jj)
        end do
! inverse of G (scaled)
        gi = 0.d0
        do jj = 1, n
            gi(jj, jj) = 1.d0
        end do
        allocate (sm(n, n))
        do jj = 1, n
            sm = gm
            z = gi(:, jj)
            call gauss_solve(n, sm, z, ier2)
            if (ier2 .ne. 0) call utmess('F', 'REGLAGE_4')
            gi(:, jj) = z
        end do
        deallocate (sm)
! start: x from the equality KKT system (scaled), equalities active
        xs = xs/dg
        q = 0
        do ii = 1, neq
            q = q+1
            nn(:, q) = emat(ii, :)*dg
            aid(q) = -ii
            u(q) = 0.d0
        end do
        na = 0
        itmax = 50+10*ncon
        do nit = 1, itmax
! ----- most violated inequality (relative to the row norm)
            ip = 0
            worst = 0.d0
            do ii = 1, ncon
                if (any(aid(1:q) .eq. ii)) cycle
                np = -cmat(ii, :)*dg
                cn = sqrt(dot_product(np, np))
                if (cn .eq. 0.d0) cycle
                sp = (dot_product(np, xs)+dvec(ii))/cn
                if (sp .lt. -1.d-12*(abs(dvec(ii))/cn+sqrt(dot_product(xs, xs))) .and. &
                    sp .lt. worst) then
                    worst = sp
                    ip = ii
                end if
            end do
            if (ip .eq. 0) exit
            np = -cmat(ip, :)*dg
            cn = sqrt(dot_product(np, np))
            np = np/cn
            sp = dot_product(np, xs)+dvec(ip)/cn
            up = 0.d0
            do
! ------------- z = H np, r = N* np
                call gi_dirs(n, q, nn, gi, np, z, r)
                zn = sqrt(dot_product(z, z))
                vv = sqrt(dot_product(matmul(gi, np), matmul(gi, np)))
                t2 = huge(1.d0)
                if (zn .gt. 1.d-12*vv) t2 = -sp/dot_product(z, np)
                t1 = huge(1.d0)
                il = 0
                do kq = 1, q
                    if (aid(kq) .lt. 0) cycle
                    if (r(kq) .gt. 0.d0) then
                        if (u(kq)/r(kq) .lt. t1) then
                            t1 = u(kq)/r(kq)
                            il = kq
                        end if
                    end if
                end do
                tt = min(t1, t2)
                if (tt .ge. huge(1.d0)) call utmess('F', 'REGLAGE_11')
                eqa = t2 .lt. huge(1.d0)
                if (eqa) then
                    xs = xs+tt*z
                    sp = sp+tt*dot_product(z, np)
                end if
                u(1:q) = u(1:q)-tt*r(1:q)
                up = up+tt
                if (eqa .and. t2 .le. t1) then
! ----------------- full step: p joins the active set
                    q = q+1
                    nn(:, q) = np
                    aid(q) = ip
                    u(q) = up
                    exit
                end if
! ------------- partial step: the inequality il leaves the active set
                nn(:, il:q-1) = nn(:, il+1:q)
                aid(il:q-1) = aid(il+1:q)
                u(il:q-1) = u(il+1:q)
                q = q-1
            end do
        end do
        if (nit .gt. itmax) call utmess('F', 'REGLAGE_12', si=itmax)
        xs = xs*dg
        na = 0
        do kq = 1, q
            if (aid(kq) .gt. 0) then
                na = na+1
                ia(na) = aid(kq)
                ua(na) = u(kq)
            end if
        end do
        deallocate (gm, gi, emat, evec, dg, nn, u, aid, z, r, np)
    end subroutine dual_active_set
!
    subroutine gi_dirs(n, q, nn, gi, np, z, r)
! Primal and dual directions of the dual method for the active normals
! nn(:, 1:q): z = (G^-1 - G^-1 N S^-1 N'G^-1) np, r = S^-1 N'G^-1 np,
! S = N'G^-1 N.
        integer(kind=8), intent(in) :: n, q
        real(kind=8), intent(in) :: nn(n, *), gi(n, n), np(n)
        real(kind=8), intent(out) :: z(n), r(*)
        real(kind=8), allocatable :: w(:, :), sm(:, :), rv(:)
        integer(kind=8) :: ier3
        z = matmul(gi, np)
        if (q .eq. 0) return
        allocate (w(n, q), sm(q, q), rv(q))
        w = matmul(gi, nn(:, 1:q))
        sm = matmul(transpose(nn(:, 1:q)), w)
        rv = matmul(transpose(w), np)
        call gauss_solve(q, sm, rv, ier3)
        if (ier3 .ne. 0) call utmess('F', 'REGLAGE_11')
        r(1:q) = rv
        z = z-matmul(w, rv)
        deallocate (w, sm, rv)
    end subroutine gi_dirs
!
    subroutine gauss_solve(n, m, r, ier)
! Solve m y = r (r overwritten) by Gauss elimination with partial pivoting;
! ier = 1 if a pivot is below 1e-12 times the largest entry of m.
        integer(kind=8), intent(in) :: n
        real(kind=8), intent(inout) :: m(n, n), r(n)
        integer(kind=8), intent(out) :: ier
        integer(kind=8) :: c, l, p
        real(kind=8) :: amax, f, tmp(n), s
        ier = 0
        amax = maxval(abs(m))
        if (amax .eq. 0.d0) then
            ier = 1
            return
        end if
        do c = 1, n
            p = c-1+maxloc(abs(m(c:n, c)), 1)
            if (abs(m(p, c)) .le. 1.d-12*amax) then
                ier = 1
                return
            end if
            if (p .ne. c) then
                tmp = m(c, :)
                m(c, :) = m(p, :)
                m(p, :) = tmp
                s = r(c)
                r(c) = r(p)
                r(p) = s
            end if
            do l = c+1, n
                f = m(l, c)/m(c, c)
                m(l, c:n) = m(l, c:n)-f*m(c, c:n)
                r(l) = r(l)-f*r(c)
            end do
        end do
        do c = n, 1, -1
            r(c) = (r(c)-dot_product(m(c, c+1:n), r(c+1:n)))/m(c, c)
        end do
    end subroutine gauss_solve
!
end subroutine op0009
