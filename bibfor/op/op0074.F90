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

subroutine op0074()
    use kelvin_module, only: kel_fit, kel_fit_units
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_CHAINE_KELVIN
!
!     Fit of the creep compliance C(t, t0) = PHI/E_REF of a table (that of
!     CALC_LOI_DIFFEREE) by a Kelvin chain with an aging amplitude, see
!     kelvin_module: C = A(t0) sum a_mu (1 - exp(-(t - t0)/tau_mu)).
!     Table: one row per unit (NUME_ORDRE, TAU, J_KELVIN = a_mu) and one row
!     per loading age (AGE_CHARG, COEF_VIEIL = A(t0), ERREUR_MAX).
!     With AMPLITUDE='CHAINON', C = sum J_mu(t0) (1 - exp(-(t - t0)/tau_mu)):
!     one row per loading age and unit (NUME_ORDRE, TAU, AGE_CHARG, J_KELVIN)
!     and one row per loading age (AGE_CHARG, ERREUR_MAX).
!
! ----------------------------------------------------------------------
#include "asterf_types.h"
#include "asterc/getres.h"
#include "asterfort/getvid.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/jedetr.h"
#include "asterfort/jeveuo.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/tbexve.h"
#include "asterfort/titre.h"
#include "asterfort/utmess.h"
!
    character(len=8) :: resu, tabl
    character(len=16) :: concep, nomcmd
    character(len=24) :: tmp, nompar(6), nomr(3)
    character(len=8) :: typpar(6)
    character(len=16) :: ampl
    character(len=4) :: kty
    integer(kind=8) :: nbret, n, nchk, i, j, k, npt, nt0, ntau, nit, i1, i2, ivbid(1)
    real(kind=8) :: xmin, xmax, prec, smooth, vr(3)
    real(kind=8), allocatable :: t0v(:), tv(:), phi(:), eref(:), xi(:), c(:), tau(:)
    real(kind=8), allocatable :: t0s(:), a(:), amp(:), err(:), aj(:, :)
    integer(kind=8), allocatable :: it0(:)
    real(kind=8), pointer :: rv(:) => null()
    complex(kind=8) :: cbid(1)
    character(len=8) :: kbid(1)
!
    call infmaj()
    call getres(resu, concep, nomcmd)
    cbid(1) = dcmplx(0.d0, 0.d0)
    kbid(1) = ' '
    call getvid(' ', 'TABLE', scal=tabl, nbret=nbret)
    call getvr8(' ', 'PRECISION', scal=prec, nbret=nbret)
    call getvtx(' ', 'AMPLITUDE', scal=ampl, nbret=nbret)
    smooth = 0.d0
    if (ampl .eq. 'CHAINON') call getvr8(' ', 'LISSAGE', scal=smooth, nbret=nbret)
!
! - Columns of the table
!
    tmp = '&&OP0074.COL'
    nompar(1:4) = [character(len=24) :: 'AGE_CHARG', 'AGE', 'PHI', 'E_REF']
    do i = 1, 4
        call tbexve(tabl, nompar(i), tmp, 'V', nchk, kty)
        if (i .eq. 1) then
            n = nchk
            allocate (t0v(n), tv(n), phi(n), eref(n))
        else if (nchk .ne. n) then
            call utmess('F', 'KELVIN_1', sk=nompar(i))
        end if
        call jeveuo(tmp, 'L', vr=rv)
        select case (i)
        case (1)
            t0v = rv(1:n)
        case (2)
            tv = rv(1:n)
        case (3)
            phi = rv(1:n)
        case default
            eref = rv(1:n)
        end select
        call jedetr(tmp)
    end do
!
! - Points of the fit: durations > 0 and compliances > 0
!
    allocate (xi(n), c(n), it0(n), t0s(n))
    npt = 0
    nt0 = 0
    do k = 1, n
        if (tv(k)-t0v(k) .le. 0.d0 .or. phi(k) .le. 0.d0 .or. eref(k) .le. 0.d0) cycle
        npt = npt+1
        xi(npt) = tv(k)-t0v(k)
        c(npt) = phi(k)/eref(k)
        j = 0
        do i = 1, nt0
            if (abs(t0s(i)-t0v(k)) .le. 1.d-10*abs(t0v(k))) j = i
        end do
        if (j .eq. 0) then
            nt0 = nt0+1
            t0s(nt0) = t0v(k)
            j = nt0
        end if
        it0(npt) = j
    end do
    if (npt .eq. 0) call utmess('F', 'KELVIN_2')
!
! - Retardation times: given, or the half decades from a decade below the
!   shortest duration to a decade above the longest
!
    call getvr8(' ', 'TAU', nbval=0, nbret=ntau)
    ntau = -ntau
    if (ntau .gt. 0) then
        allocate (tau(ntau))
        call getvr8(' ', 'TAU', nbval=ntau, vect=tau, nbret=nbret)
    else
        xmin = minval(xi(1:npt))
        xmax = maxval(xi(1:npt))
        i1 = 2*(floor(log10(xmin))-1)
        i2 = 2*(ceiling(log10(xmax))+1)
        ntau = i2-i1+1
        allocate (tau(ntau))
        do i = 1, ntau
            tau(i) = 10.d0**(0.5d0*(i1+i-1))
        end do
    end if
    if (npt .lt. ntau) call utmess('F', 'KELVIN_3', ni=2, vali=[npt, ntau])
!
    allocate (a(ntau), amp(nt0), err(nt0), aj(ntau, nt0))
    if (ampl .eq. 'CHAINON') then
        do j = 1, nt0
            k = count(it0(1:npt) .eq. j)
            if (k .lt. ntau) call utmess('F', 'KELVIN_5', ni=2, vali=[k, ntau], sr=t0s(j))
        end do
        call kel_fit_units(npt, it0(1:npt), xi(1:npt), c(1:npt), nt0, ntau, tau, smooth, aj, &
                           err)
    else
        call kel_fit(npt, it0(1:npt), xi(1:npt), c(1:npt), nt0, ntau, tau, a, amp, err, nit)
    end if
    if (maxval(err) .gt. prec) call utmess('A', 'KELVIN_4', nr=2, valr=[maxval(err), prec])
!
! - Table
!
    call tbcrsd(resu, 'G')
    call titre()
    if (ampl .eq. 'CHAINON') then
        nompar(1:5) = [character(len=24) :: 'NUME_ORDRE', 'TAU', 'AGE_CHARG', 'J_KELVIN', &
                       'ERREUR_MAX']
        typpar(1:5) = [character(len=8) :: 'I', 'R', 'R', 'R', 'R']
        call tbajpa(resu, 5_8, nompar, typpar)
        do j = 1, nt0
            do i = 1, ntau
                ivbid(1) = i
                vr = [tau(i), t0s(j), aj(i, j)]
                call tbajli(resu, 4_8, nompar, ivbid, vr, cbid, kbid, 0_8)
            end do
        end do
        ivbid(1) = 0
        do j = 1, nt0
            nomr(1:2) = [nompar(3), nompar(5)]
            vr(1:2) = [t0s(j), err(j)]
            call tbajli(resu, 2_8, nomr, ivbid, vr, cbid, kbid, 0_8)
        end do
    else
        nompar = [character(len=24) :: 'NUME_ORDRE', 'TAU', 'J_KELVIN', 'AGE_CHARG', 'COEF_VIEIL', &
                  'ERREUR_MAX']
        typpar = [character(len=8) :: 'I', 'R', 'R', 'R', 'R', 'R']
        call tbajpa(resu, 6_8, nompar, typpar)
        do i = 1, ntau
            nomr = nompar(1:3)
            vr(1) = tau(i)
            vr(2) = a(i)
            ivbid(1) = i
            call tbajli(resu, 3_8, nomr, ivbid, vr(1:2), cbid, kbid, 0_8)
        end do
        ivbid(1) = 0
        do j = 1, nt0
            nomr = nompar(4:6)
            vr = [t0s(j), amp(j), err(j)]
            call tbajli(resu, 3_8, nomr, ivbid, vr, cbid, kbid, 0_8)
        end do
    end if
    deallocate (t0v, tv, phi, eref, xi, c, it0, t0s, tau, a, amp, err, aj)
!
end subroutine
