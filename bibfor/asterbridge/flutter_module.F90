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

module flutter_module
! ----------------------------------------------------------------------
!
!     Multimode flutter of a bridge deck in its modal basis (p-k method).
!
!     Each strip s of length L_s moves as x_s = (h, alpha) = T_s q: h the
!     vertical displacement, positive DOWNWARDS, alpha the rotation about
!     z x d (d the wind direction), positive nose-up; q the modal coordinates
!     of unit modal masses. In harmonic motion at omega its self-excited forces
!     are moved to the left-hand side as -omega^2 Ma + i omega Ca + Ka:
!
!     * Theodorsen's thin aerofoil (half-chord b, elastic axis a half-chords
!       aft of mid-chord, k = omega b / U, C(k) = H1(k) / (H1(k) + i H0(k)),
!       Hankel functions of the second kind), lift L upwards and moment M nose-up:
!         L = pi rho b^2 (h'' + U a' - b a a'') + 2 pi rho U b C(k) Q,
!         M = pi rho b^2 (b a h'' - U b (1/2 - a) a' - b^2 (1/8 + a^2) a'')
!             + 2 pi rho U b^2 (a + 1/2) C(k) Q,
!         Q = h' + U alpha + b (1/2 - a) alpha'
!       (h down: m h'' + ... = -L, I alpha'' + ... = M).
!     * Scanlan's flutter derivatives tabulated against K = B omega / U (lift L
!       and h downwards, M and alpha nose-up), q = rho U^2 / 2:
!         L = q B [K H1* h'/U + K H2* B a'/U + K^2 H3* a + K^2 H4* h/B]
!         M = q B^2 [K A1* h'/U + K A2* B a'/U + K^2 A3* a + K^2 A4* h/B]
!       i.e. on the left-hand side Z = -q K^2 [[H4* + i H1*, B (H3* + i H2*)],
!       [B (A4* + i A1*), B^2 (A3* + i A2*)]], Ka = Re Z, Ca = Im Z / omega.
!
!     The p-k iteration follows each branch from its modal frequency: the
!     aerodynamic matrices are frozen at the current omega, the eigenvalue p of
!     the state problem nearest to i omega is taken, until Im p = omega; the
!     damping ratio of the branch is -Re p / |p|. The flutter speed is the first
!     zero of the least damping ratio over the sweep, refined by bisection.
!
! ----------------------------------------------------------------------
    implicit none
    private
    public :: flt_theodorsen_c, flt_branches, flt_data
!
    real(kind=8), parameter :: pi = 3.141592653589793238d0
!
    type flt_data
        integer(kind=8) :: kind = 1
        real(kind=8) :: rho = 1.25d0, b = 1.d0, a = 0.d0
        real(kind=8), allocatable :: om(:), zeta(:), len(:), t(:, :, :), der(:, :)
    end type flt_data
!
contains
!
! ----------------------------------------------------------------------
!   Theodorsen's function C(k), k > 0.
! ----------------------------------------------------------------------
    function flt_theodorsen_c(k) result(c)
        real(kind=8), intent(in) :: k
        complex(kind=8) :: c, h0, h1
!
        h0 = cmplx(bessel_j0(k), -bessel_y0(k), kind=8)
        h1 = cmplx(bessel_j1(k), -bessel_y1(k), kind=8)
        c = h1/(h1+(0.d0, 1.d0)*h0)
    end function flt_theodorsen_c
!
! ----------------------------------------------------------------------
!   Scanlan derivatives (H1..H4, A1..A4) at K: linear between the rows of
!   der(9, nrow) (K increasing), held flat outside.
! ----------------------------------------------------------------------
    function scanlan_at(der, k) result(v)
        real(kind=8), intent(in) :: der(:, :), k
        real(kind=8) :: v(8), t
        integer(kind=8) :: nr, i
!
        nr = size(der, 2)
        if (nr .eq. 1 .or. k .le. der(1, 1)) then
            v = der(2:9, 1)
        else if (k .ge. der(1, nr)) then
            v = der(2:9, nr)
        else
            do i = 1, nr-1
                if (k .lt. der(1, i+1)) exit
            end do
            t = (k-der(1, i))/(der(1, i+1)-der(1, i))
            v = der(2:9, i)+t*(der(2:9, i+1)-der(2:9, i))
        end if
    end function scanlan_at
!
! ----------------------------------------------------------------------
!   Strip matrices per unit length at (U, omega): ma (real), ca, ka.
! ----------------------------------------------------------------------
    subroutine strip_mats(f, u, om, ma, ca, ka)
        type(flt_data), intent(in) :: f
        real(kind=8), intent(in) :: u, om
        real(kind=8), intent(out) :: ma(2, 2)
        complex(kind=8), intent(out) :: ca(2, 2), ka(2, 2)
        real(kind=8) :: b, a, k, pb2, q, h(8)
        complex(kind=8) :: c, two, z(2, 2)
!
        ma = 0.d0
        if (f%kind .eq. 1) then
            b = f%b
            a = f%a
            k = max(1.d-4, om*b/u)
            c = flt_theodorsen_c(k)
            pb2 = pi*f%rho*b*b
            two = 2.d0*pi*f%rho*u*b*c
            ma(1, 1) = pb2
            ma(1, 2) = -pb2*b*a
            ma(2, 1) = -pb2*b*a
            ma(2, 2) = pb2*b*b*(0.125d0+a*a)
            ca(1, 1) = two
            ca(1, 2) = pb2*u+two*b*(0.5d0-a)
            ca(2, 1) = -two*b*(a+0.5d0)
            ca(2, 2) = pb2*u*b*(0.5d0-a)-two*b*(a+0.5d0)*b*(0.5d0-a)
            ka(1, 1) = 0.d0
            ka(1, 2) = two*u
            ka(2, 1) = 0.d0
            ka(2, 2) = -two*u*b*(a+0.5d0)
        else
            b = f%b
            k = b*om/u
            q = 0.5d0*f%rho*u*u
            h = scanlan_at(f%der, k)
            z(1, 1) = -q*k*k*cmplx(h(4), h(1), kind=8)
            z(1, 2) = -q*k*k*b*cmplx(h(3), h(2), kind=8)
            z(2, 1) = -q*k*k*b*cmplx(h(8), h(5), kind=8)
            z(2, 2) = -q*k*k*b*b*cmplx(h(7), h(6), kind=8)
            ka = cmplx(real(z, kind=8), 0.d0, kind=8)
            ca = cmplx(aimag(z)/om, 0.d0, kind=8)
        end if
    end subroutine strip_mats
!
! ----------------------------------------------------------------------
!   Eigenvalues of the p-k problem at (U, omega): p (2m), ok false on failure.
! ----------------------------------------------------------------------
    subroutine pk_eig(f, u, om, p, ok)
        type(flt_data), intent(in) :: f
        real(kind=8), intent(in) :: u, om
        complex(kind=8), intent(out) :: p(:)
        logical, intent(out) :: ok
#include "asterf_types.h"
#include "blas/zggev.h"
        complex(kind=8), allocatable :: mm(:, :), cm(:, :), km(:, :), sa(:, :), sb(:, :)
        complex(kind=8), allocatable :: alpha(:), beta(:), work(:)
        complex(kind=8) :: ca(2, 2), ka(2, 2), vl(1, 1), vr(1, 1)
        real(kind=8) :: ma(2, 2)
        real(kind=8), allocatable :: rwork(:)
        integer(kind=8) :: m, i, s, info8
        blas_int :: b_n, b_lda, b_ldb, b_ldvl, b_ldvr, b_lwork, b_info
!
        m = size(f%om)
        allocate (mm(m, m), cm(m, m), km(m, m), sa(2*m, 2*m), sb(2*m, 2*m))
        allocate (alpha(2*m), beta(2*m), work(8*m), rwork(16*m))
        mm = (0.d0, 0.d0)
        cm = (0.d0, 0.d0)
        km = (0.d0, 0.d0)
        do i = 1, m
            mm(i, i) = (1.d0, 0.d0)
            cm(i, i) = 2.d0*f%zeta(i)*f%om(i)
            km(i, i) = f%om(i)**2
        end do
        call strip_mats(f, u, om, ma, ca, ka)
        do s = 1, size(f%len)
            mm = mm+f%len(s)*matmul(transpose(f%t(:, :, s)), matmul(ma, f%t(:, :, s)))
            cm = cm+f%len(s)*matmul(transpose(f%t(:, :, s)), matmul(ca, f%t(:, :, s)))
            km = km+f%len(s)*matmul(transpose(f%t(:, :, s)), matmul(ka, f%t(:, :, s)))
        end do
! [0 I; -K -C] x = p [I 0; 0 M] x
        sa = (0.d0, 0.d0)
        sb = (0.d0, 0.d0)
        do i = 1, m
            sa(i, m+i) = (1.d0, 0.d0)
            sb(i, i) = (1.d0, 0.d0)
        end do
        sa(m+1:2*m, 1:m) = -km
        sa(m+1:2*m, m+1:2*m) = -cm
        sb(m+1:2*m, m+1:2*m) = mm
        b_n = to_blas_int(2*m)
        b_lda = b_n
        b_ldb = b_n
        b_ldvl = 1
        b_ldvr = 1
        b_lwork = to_blas_int(8*m)
        call zggev('N', 'N', b_n, sa, b_lda, sb, b_ldb, alpha, beta, vl, b_ldvl, vr, b_ldvr, &
                   work, b_lwork, rwork, b_info)
        info8 = b_info
        ok = info8 .eq. 0 .and. all(abs(beta) .gt. 0.d0)
        if (ok) p = alpha/beta
    end subroutine pk_eig
!
! ----------------------------------------------------------------------
!   The branches at speed U: frequency (rad/s) and damping ratio per mode.
! ----------------------------------------------------------------------
    subroutine flt_branches(f, u, omb, zb, ok)
        type(flt_data), intent(in) :: f
        real(kind=8), intent(in) :: u
        real(kind=8), intent(out) :: omb(:), zb(:)
        logical, intent(out) :: ok
        complex(kind=8), allocatable :: p(:)
        complex(kind=8) :: pick
        real(kind=8) :: om, best, w0
        integer(kind=8) :: m, j, it, i
!
        m = size(f%om)
        allocate (p(2*m))
        do j = 1, m
            w0 = f%om(j)
            om = w0
            pick = cmplx(0.d0, om, kind=8)
            do it = 1, 200
                call pk_eig(f, u, om, p, ok)
                if (.not. ok) return
                best = huge(1.d0)
                do i = 1, 2*m
                    if (aimag(p(i)) .le. 0.d0) cycle
                    if (abs(aimag(p(i))-om) .lt. best) then
                        best = abs(aimag(p(i))-om)
                        pick = p(i)
                    end if
                end do
                if (abs(aimag(pick)-om) .lt. 1.d-12*w0) then
                    om = aimag(pick)
                    exit
                end if
                om = aimag(pick)
            end do
            omb(j) = om
            zb(j) = -real(pick, kind=8)/abs(pick)
        end do
        ok = .true.
    end subroutine flt_branches
!
end module flutter_module
