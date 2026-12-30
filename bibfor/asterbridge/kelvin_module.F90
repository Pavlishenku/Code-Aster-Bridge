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

module kelvin_module
! ----------------------------------------------------------------------
!
!     Fit of a creep compliance by a Kelvin chain with an aging amplitude:
!
!       C(t, t0) = A(t0) sum_mu a_mu (1 - exp(-(t - t0)/tau_mu)),
!
!     the retardation times tau_mu being given, a_mu >= 0 and A(t0) > 0,
!     A = 1 at the first loading age. The relative residuals
!     (model - C)/C are minimised in the least-squares sense by alternating
!     a non-negative least-squares fit of a (Lawson and Hanson, Solving
!     Least Squares Problems, 1974, chapter 23) and the closed-form fit of
!     A(t0) at each loading age. A product form C = B(t0) f(t - t0) with the
!     same durations at every loading age gives A(t0) = B(t0)/B(t0_1)
!     whatever the quality of the fit of f.
!
!     A law that is not of the product form (fib Model Code 2010) takes one
!     amplitude per unit and per loading age instead (kel_fit_units):
!
!       C(t, t0) = sum_mu J_mu(t0) (1 - exp(-(t - t0)/tau_mu)),  J_mu >= 0,
!
!     one non-negative least-squares fit per loading age. The units are nearly
!     dependent, so that the plain fit gives a jagged spectrum which varies
!     abruptly from one age to the next; the second differences of J_mu over
!     mu, relative to the largest compliance of the age and weighted by
!     smooth, are minimised with the residuals (Tikhonov regularisation).
!     This tends to the continuous retardation spectrum of Bazant and Xi
!     (J. Eng. Mech. 121, 1995), smooth in log(tau).
!
! ----------------------------------------------------------------------
    implicit none
    private
    public :: kel_nnls, kel_fit, kel_fit_units
!
contains
!
! - Least squares on the columns of the passive set: min |M(:, p) z - b|
!
    subroutine ls_passive(m, n, mat, b, pas, z)
        integer(kind=8), intent(in) :: m, n
        real(kind=8), intent(in) :: mat(m, n), b(m)
        logical, intent(in) :: pas(n)
        real(kind=8), intent(out) :: z(n)
        real(kind=8) :: q(m, n), r(n, n), y(n), s
        integer(kind=8) :: idx(n), np, i, j, k
! modified Gram-Schmidt QR of the passive columns, reorthogonalised once
        np = 0
        do j = 1, n
            if (pas(j)) then
                np = np+1
                idx(np) = j
            end if
        end do
        z = 0.d0
        if (np .eq. 0) return
        r = 0.d0
        do k = 1, np
            q(:, k) = mat(:, idx(k))
            do j = 1, 2
                do i = 1, k-1
                    s = dot_product(q(:, i), q(:, k))
                    r(i, k) = r(i, k)+s
                    q(:, k) = q(:, k)-s*q(:, i)
                end do
            end do
            r(k, k) = sqrt(dot_product(q(:, k), q(:, k)))
            if (r(k, k) .gt. 0.d0) q(:, k) = q(:, k)/r(k, k)
        end do
        do k = 1, np
            y(k) = dot_product(q(:, k), b)
        end do
        do k = np, 1, -1
            s = y(k)
            do j = k+1, np
                s = s-r(k, j)*y(j)
            end do
            y(k) = 0.d0
            if (r(k, k) .gt. 0.d0) y(k) = s/r(k, k)
        end do
        do k = 1, np
            z(idx(k)) = y(k)
        end do
    end subroutine ls_passive
!
! - Non-negative least squares min |M x - b|, x >= 0 (Lawson and Hanson,
!   algorithm NNLS); the columns of M are scaled to unit norm inside
!
    subroutine kel_nnls(m, n, mat, b, x)
        integer(kind=8), intent(in) :: m, n
        real(kind=8), intent(in) :: mat(m, n), b(m)
        real(kind=8), intent(out) :: x(n)
        real(kind=8) :: ms(m, n), sc(n), w(n), z(n), alpha, tol, wmax
        logical :: pas(n)
        integer(kind=8) :: j, jmax, iter, inner
!
        do j = 1, n
            sc(j) = sqrt(dot_product(mat(:, j), mat(:, j)))
            if (sc(j) .le. 0.d0) sc(j) = 1.d0
            ms(:, j) = mat(:, j)/sc(j)
        end do
        tol = 1.d-12*sqrt(dot_product(b, b))
        x = 0.d0
        pas = .false.
        do iter = 1, 3*n
            w = matmul(transpose(ms), b-matmul(ms, x))
            jmax = 0
            wmax = tol
            do j = 1, n
                if (.not. pas(j) .and. w(j) .gt. wmax) then
                    wmax = w(j)
                    jmax = j
                end if
            end do
            if (jmax .eq. 0) exit
            pas(jmax) = .true.
            do inner = 1, 3*n
                call ls_passive(m, n, ms, b, pas, z)
                if (all(z .gt. 0.d0 .or. .not. pas)) then
                    x = z
                    exit
                end if
                alpha = 1.d0
                do j = 1, n
                    if (pas(j) .and. z(j) .le. 0.d0) alpha = min(alpha, x(j)/(x(j)-z(j)))
                end do
                x = x+alpha*(z-x)
                do j = 1, n
                    if (pas(j) .and. x(j) .le. 1.d-14*maxval(abs(x))) then
                        pas(j) = .false.
                        x(j) = 0.d0
                    end if
                end do
            end do
        end do
        x = x/sc
    end subroutine kel_nnls
!
! - Fit of the chain: npt points (loading age index it0(k), duration xi(k)
!   > 0, compliance c(k) > 0), nt0 loading ages, ntau retardation times.
!   Out: a (ntau), amp (nt0), errors max |model - C|/C per loading age, and
!   the number of alternations
!
    subroutine kel_fit(npt, it0, xi, c, nt0, ntau, tau, a, amp, err, nit)
        integer(kind=8), intent(in) :: npt, it0(npt), nt0, ntau
        real(kind=8), intent(in) :: xi(npt), c(npt), tau(ntau)
        real(kind=8), intent(out) :: a(ntau), amp(nt0), err(nt0)
        integer(kind=8), intent(out) :: nit
        real(kind=8) :: g(npt, ntau), mat(npt, ntau), b(npt), f(npt), num(nt0), den(nt0)
        real(kind=8) :: res, resold, s
        integer(kind=8) :: k, j
!
        do j = 1, ntau
            g(:, j) = 1.d0-exp(-xi/tau(j))
        end do
        amp = 1.d0
        b = 1.d0
        resold = huge(1.d0)
        do nit = 1, 500
! a for the current amplitudes: rows weighted by 1/C
            do k = 1, npt
                mat(k, :) = amp(it0(k))*g(k, :)/c(k)
            end do
            call kel_nnls(npt, ntau, mat, b, a)
! amplitudes for the current chain
            f = matmul(g, a)
            num = 0.d0
            den = 0.d0
            do k = 1, npt
                num(it0(k)) = num(it0(k))+f(k)/c(k)
                den(it0(k)) = den(it0(k))+(f(k)/c(k))**2
            end do
            do j = 1, nt0
                if (den(j) .gt. 0.d0) amp(j) = num(j)/den(j)
            end do
            s = amp(1)
            amp = amp/s
            a = a*s
            f = matmul(g, a)
            res = 0.d0
            do k = 1, npt
                res = res+(amp(it0(k))*f(k)/c(k)-1.d0)**2
            end do
            if (resold-res .le. 1.d-13*max(res, 1.d-30) .or. res .lt. 1.d-28) exit
            resold = res
        end do
        nit = min(nit, 500_8)
        err = 0.d0
        do k = 1, npt
            err(it0(k)) = max(err(it0(k)), abs(amp(it0(k))*f(k)/c(k)-1.d0))
        end do
    end subroutine kel_fit
!
! - Fit of one amplitude per unit and per loading age: same points as
!   kel_fit; smooth >= 0 weights the second differences of the spectrum.
!   Out: aj (ntau, nt0), errors max |model - C|/C per loading age
!
    subroutine kel_fit_units(npt, it0, xi, c, nt0, ntau, tau, smooth, aj, err)
        integer(kind=8), intent(in) :: npt, it0(npt), nt0, ntau
        real(kind=8), intent(in) :: xi(npt), c(npt), tau(ntau), smooth
        real(kind=8), intent(out) :: aj(ntau, nt0), err(nt0)
        real(kind=8) :: mat(npt+ntau, ntau), b(npt+ntau), cmax
        integer(kind=8) :: k, j, i, n
!
        do j = 1, nt0
            mat = 0.d0
            b = 0.d0
            n = 0
            cmax = 0.d0
            do k = 1, npt
                if (it0(k) .ne. j) cycle
                n = n+1
                mat(n, :) = (1.d0-exp(-xi(k)/tau(:)))/c(k)
                b(n) = 1.d0
                cmax = max(cmax, c(k))
            end do
            if (smooth .gt. 0.d0) then
                do i = 1, ntau-2
                    n = n+1
                    mat(n, i:i+2) = smooth/cmax*[1.d0, -2.d0, 1.d0]
                end do
            end if
            call kel_nnls(n, ntau, mat(1:n, :), b(1:n), aj(:, j))
            err(j) = 0.d0
            do k = 1, npt
                if (it0(k) .ne. j) cycle
                err(j) = max(err(j), abs(sum(aj(:, j)*(1.d0-exp(-xi(k)/tau(:))))/c(k)-1.d0))
            end do
        end do
    end subroutine kel_fit_units
!
end module kelvin_module
