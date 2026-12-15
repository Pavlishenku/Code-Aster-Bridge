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

subroutine op0084()
    use barre_module
    use barre_aster_module
    use delayed_module, only: dly_relax_ec2
    use poutre_courbe_module, only: pco_section
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_PERTES_PRECONT
!
!     Losses of a prestressing tendon of CALC_PRECONT_BARRE (rows CABLE of
!     its table: abscissa along the path, eccentricities, tension), at
!     each of its abscissae, EN 1992-1-1:
!
!     - concrete stress at the level of the tendon, from the internal
!       forces of a table of POST_BARRE (linear between its stations of
!       the element), compression negative:
!         sigma_c = N / A + MFY ez / IY - MFZ ey / IZ
!       (ey, ez in the local axes of the element);
!     - elastic shortening of the concrete when n tendons are tensioned one
!       after the other (5.10.5.1 (2), mean loss of a tendon):
!         dP_el = Ap Ep (n - 1) / (2 n) (-sigma_c) / Ecm(t)
!     - time-dependent losses (5.10.6 (2), expression 5.46):
!         dP = Ap (|eps_cs| Ep + 0.8 dsigma_pr + Ep / Ecm phi (-sigma_c,QP))
!              / (1 + Ep / Ecm Ap / Ac (1 + Ac ez**2 / IY + Ac ey**2 / IZ)
!                 (1 + 0.8 phi))
!       with the relaxation dsigma_pr of 3.3.2 (7) (class, rho_1000, fpk,
!       duration) at the initial stress sigma_pi = P / Ap after the
!       instantaneous losses, or given.
!
!     The table has a row CABLE per row of the tendon: the tensions before
!     and after each loss, the stresses and the losses (forces, positive
!     for a loss). Its columns ABSC and TENSION (final tension) can be
!     applied by CALC_PRECONT_BARRE (TABLE_TENSION).
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/getvid.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/jedetr.h"
#include "asterfort/jeveuo.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/tbexve.h"
#include "asterfort/utmess.h"
!
    integer(kind=8), parameter :: npar = 12
    character(len=16), parameter :: nompar(npar) = (/ &
                                    'TYPE            ', 'ABSC            ', &
                                    'EY              ', 'EZ              ', &
                                    'TENSION_INIT    ', 'SIGMA_C_INIT    ', &
                                    'PERTE_ELAS      ', 'TENSION_INST    ', &
                                    'SIGMA_C_QP      ', 'PERTE_RELAX     ', &
                                    'PERTE_DIFF      ', 'TENSION         '/)
    character(len=3), parameter :: typpar(npar) = (/'K8 ', 'R  ', 'R  ', 'R  ', 'R  ', 'R  ', &
                                                    'R  ', 'R  ', 'R  ', 'R  ', 'R  ', 'R  '/)
!
    character(len=8) :: resu, model, carael, chmat, tabc, tabe, vk(1)
    character(len=16) :: concep, k16bid
    character(len=24) :: grno
    integer(kind=8) :: nbret, nr, i, j, ns, nn, iord, ncls, nbcab, vint(1)
    real(kind=8) :: ap, ep, ecm0, ecm, phi, eps, dpr, rho, fpk, hours, tol, ltot, x, xl
    real(kind=8) :: ey, ez, den, vreal(11)
    complex(kind=8) :: vc(1)
    logical :: lelas, ldiff, lrelax
    integer(kind=8), allocatable :: pno(:), pcel(:), nodes(:, :)
    aster_logical, allocatable :: prev(:)
    real(kind=8), allocatable :: pabs(:), pgl(:, :, :), cs(:), cy(:), cz(:), cp(:)
    real(kind=8), allocatable :: p0(:), sci(:), pel(:), pin(:), sqp(:), prl(:), pdf(:)
    type(bar_section), allocatable :: secs(:)
    type(bar_path_geo) :: pg
    integer(kind=8), allocatable :: ist(:)
    integer(kind=8) :: nst
    real(kind=8) :: sga, sgy, sgz
    real(kind=8), pointer :: tr(:) => null()
!
    call infmaj()
    call getres(resu, concep, k16bid)
    call getvid(' ', 'MODELE', scal=model, nbret=nbret)
    call getvid(' ', 'CARA_ELEM', scal=carael, nbret=nbret)
    call getvid(' ', 'CHAM_MATER', scal=chmat, nbret=nbret)
    call getvtx(' ', 'GROUP_NO', scal=grno, nbret=nbret)
    call getvid(' ', 'TABLE', scal=tabc, nbret=nbret)
    call getvr8(' ', 'AIRE_CABLE', scal=ap, nbret=nbret)
    call getvr8(' ', 'MODULE_CABLE', scal=ep, nbret=nbret)
!
! - Path, sections and local axes of its elements
!
    call bar_path_geom(model, carael, grno, pg)
    pno = pg%pno
    pcel = pg%pcel
    prev = pg%prev
    pabs = pg%pabs
    nn = size(pno)
    ns = nn-1
    ltot = pabs(nn)
    tol = 1.d-9*ltot
! sections of the straight cells (those of the curved ones: pco_section)
    allocate (nodes(2, ns), secs(ns), pgl(3, 3, ns), ist(ns))
    nst = 0
    do i = 1, ns
        if (pg%lcur(i)) cycle
        nst = nst+1
        ist(nst) = i
    end do
    if (nst .gt. 0) call straight_sections()
!
! - Rows CABLE of the tendon
!
    call bar_table_rows(tabc, 'CABLE', 'ABSC', cs)
    call bar_table_rows(tabc, 'CABLE', 'EY', cy)
    call bar_table_rows(tabc, 'CABLE', 'EZ', cz)
    call bar_table_rows(tabc, 'CABLE', 'TENSION', cp)
    nr = size(cs)
    if (nr .lt. 2) call utmess('F', 'PRECONT_6', sk=tabc)
!
    allocate (p0(nr), sci(nr), pel(nr), pin(nr), sqp(nr), prl(nr), pdf(nr))
    p0 = cp
    sci = 0.d0
    pel = 0.d0
    sqp = 0.d0
    prl = 0.d0
    pdf = 0.d0
!
! - Elastic shortening
!
    call getfac('PERTE_ELAS', i)
    lelas = i .gt. 0
    if (lelas) then
        call getvid('PERTE_ELAS', 'TABLE', iocc=1, scal=tabe, nbret=nbret)
        call getvis('PERTE_ELAS', 'NUME_ORDRE', iocc=1, scal=iord, nbret=nbret)
        call getvis('PERTE_ELAS', 'NB_CABLE', iocc=1, scal=nbcab, nbret=nbret)
        call getvr8('PERTE_ELAS', 'E_BETON', iocc=1, scal=ecm0, nbret=nbret)
        call concrete_stress(tabe, iord, sci)
        pel = ap*ep*dble(nbcab-1)/(2.d0*dble(nbcab))*(-sci)/ecm0
    end if
    pin = p0-pel
!
! - Time-dependent losses
!
    call getfac('PERTE_DIFF', i)
    ldiff = i .gt. 0
    if (ldiff) then
        call getvid('PERTE_DIFF', 'TABLE', iocc=1, scal=tabe, nbret=nbret)
        call getvis('PERTE_DIFF', 'NUME_ORDRE', iocc=1, scal=iord, nbret=nbret)
        call getvr8('PERTE_DIFF', 'E_BETON', iocc=1, scal=ecm, nbret=nbret)
        call getvr8('PERTE_DIFF', 'FLUAGE', iocc=1, scal=phi, nbret=nbret)
        call getvr8('PERTE_DIFF', 'RETRAIT', iocc=1, scal=eps, nbret=nbret)
        eps = abs(eps)
        dpr = 0.d0
        call getvr8('PERTE_DIFF', 'DELTA_SIGMA_PR', iocc=1, scal=dpr, nbret=nbret)
        call getvis('PERTE_DIFF', 'CLASSE_RELAX', iocc=1, scal=ncls, nbret=nbret)
        lrelax = nbret .eq. 1
        if (lrelax) then
            call getvr8('PERTE_DIFF', 'RHO_1000', iocc=1, scal=rho, nbret=nbret)
            call getvr8('PERTE_DIFF', 'F_PRG', iocc=1, scal=fpk, nbret=nbret)
            call getvr8('PERTE_DIFF', 'DUREE', iocc=1, scal=hours, nbret=nbret)
        end if
        call concrete_stress(tabe, iord, sqp)
        do i = 1, nr
            if (lrelax) dpr = pin(i)/ap*dly_relax_ec2(ncls, rho, pin(i)/(ap*fpk), hours)
            prl(i) = ap*dpr
            call local_ecc(i, j, ey, ez)
            call section_at(j, cs(i), sga, sgy, sgz)
            den = 1.d0+ep/ecm*ap/sga*(1.d0+sga*ez**2/sgy+sga*ey**2/sgz)*(1.d0+0.8d0*phi)
            pdf(i) = ap*(eps*ep+0.8d0*dpr+ep/ecm*phi*(-sqp(i)))/den
        end do
    end if
!
! - Table
!
    call tbcrsd(resu, 'G')
    call tbajpa(resu, npar, nompar, typpar)
    vk(1) = 'CABLE'
    do i = 1, nr
        vreal = (/cs(i), cy(i), cz(i), p0(i), sci(i), pel(i), pin(i), sqp(i), prl(i), &
                  pdf(i), pin(i)-pdf(i)/)
        call tbajli(resu, npar, nompar, vint, vreal, vc, vk, 0_8)
    end do
!
contains
!
! segment of the path of the row i, eccentricities in its local axes
    subroutine local_ecc(i, m, eyl, ezl)
        integer(kind=8), intent(in) :: i
        integer(kind=8), intent(out) :: m
        real(kind=8), intent(out) :: eyl, ezl
! a row at a node belongs to the segment after it, the last to the last
        m = 1
        do while (m .lt. ns)
            if (cs(i) .lt. pabs(m+1)-tol) exit
            m = m+1
        end do
        eyl = pg%sy(m)*cy(i)
        ezl = pg%sz(m)*cz(i)
    end subroutine local_ecc
!
! sections of the straight cells of the path
    subroutine straight_sections()
        integer(kind=8), allocatable :: nd(:, :)
        type(bar_section), allocatable :: sc(:)
        real(kind=8), allocatable :: pp(:, :, :)
        allocate (nd(2, nst), sc(nst), pp(3, 3, nst))
        call bar_elem_data(model, carael, chmat, nst, pcel(ist(1:nst)), nd, sc, pp)
        secs(ist(1:nst)) = sc
    end subroutine straight_sections
!
! area and second moments of the section of segment m at the abscissa s of
! the path
    subroutine section_at(m, s, sa, siy, siz)
        integer(kind=8), intent(in) :: m
        real(kind=8), intent(in) :: s
        real(kind=8), intent(out) :: sa, siy, siz
        real(kind=8) :: sec(8), xloc
        if (pg%lcur(m)) then
            xloc = s-pabs(m)
            if (prev(m)) xloc = pabs(m+1)-s
            call pco_section(pg%els(m), min(max(xloc, 0.d0), pg%els(m)%leng), sec)
            sa = sec(1)
            siy = sec(2)
            siz = sec(3)
        else
            sa = secs(m)%a
            siy = secs(m)%iy
            siz = secs(m)%iz
        end if
    end subroutine section_at
!
! concrete stress at the tendon level, order io of a table of POST_BARRE
    subroutine concrete_stress(tab, io, sc)
        character(len=8), intent(in) :: tab
        integer(kind=8), intent(in) :: io
        real(kind=8), intent(out) :: sc(nr)
        integer(kind=8) :: m, k, np, ia, ib, mm
        integer(kind=8), pointer :: tord(:) => null(), tmai(:) => null()
        real(kind=8), allocatable :: tx(:), tf(:, :)
        real(kind=8) :: f(3), r, eyl, ezl
        character(len=3), parameter :: cmp(3) = (/'N  ', 'MFY', 'MFZ'/)
        call tbexve(tab, 'NUME_ORDRE', '&&OP0084.ORD', 'V', np)
        call jeveuo('&&OP0084.ORD', 'L', vi=tord)
        call tbexve(tab, 'NUME_MAILLE', '&&OP0084.MAI', 'V')
        call jeveuo('&&OP0084.MAI', 'L', vi=tmai)
        allocate (tx(np), tf(3, np))
        call tbexve(tab, 'ABSC', '&&OP0084.R', 'V')
        call jeveuo('&&OP0084.R', 'L', vr=tr)
        tx = tr(1:np)
        call jedetr('&&OP0084.R')
        do k = 1, 3
            call tbexve(tab, cmp(k), '&&OP0084.R', 'V')
            call jeveuo('&&OP0084.R', 'L', vr=tr)
            tf(k, :) = tr(1:np)
            call jedetr('&&OP0084.R')
        end do
        do m = 1, nr
            call local_ecc(m, mm, eyl, ezl)
            x = cs(m)-pabs(mm)
            xl = pabs(mm+1)-pabs(mm)
            if (prev(mm)) x = xl-x
! stations of the element just below and above x
            ia = 0
            ib = 0
            do k = 1, np
                if (tord(k) .ne. io .or. tmai(k) .ne. pcel(mm)) cycle
                if (tx(k) .le. x+tol) then
                    if (ia .eq. 0) then
                        ia = k
                    else if (tx(k) .ge. tx(ia)) then
                        ia = k
                    end if
                end if
                if (tx(k) .ge. x-tol) then
                    if (ib .eq. 0) then
                        ib = k
                    else if (tx(k) .le. tx(ib)) then
                        ib = k
                    end if
                end if
            end do
            if (ia .eq. 0 .or. ib .eq. 0) call utmess('F', 'PRECONT_7', nk=1, valk=(/tab/), &
                                                      ni=2, vali=(/io, pcel(mm)/), &
                                                      nr=1, valr=(/x/))
            r = 0.d0
            if (tx(ib)-tx(ia) .gt. tol) r = (x-tx(ia))/(tx(ib)-tx(ia))
            f = tf(:, ia)+r*(tf(:, ib)-tf(:, ia))
            call section_at(mm, cs(m), sga, sgy, sgz)
            sc(m) = f(1)/sga+f(2)*ezl/sgy-f(3)*eyl/sgz
        end do
        call jedetr('&&OP0084.ORD')
        call jedetr('&&OP0084.MAI')
        deallocate (tx, tf)
    end subroutine concrete_stress
!
end subroutine op0084
