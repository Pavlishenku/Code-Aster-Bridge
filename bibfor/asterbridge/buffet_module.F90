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

module buffet_module
! ----------------------------------------------------------------------
!
!     Spectral buffeting of a line-like structure (bridge deck) in its
!     modal basis: Davenport's strip theory with the quasi-steady forces of
!     Scanlan, multimode response with the cross-modal terms.
!
!     Turbulence (u along the wind, w vertical), one-sided spectra per Hz,
!     each NORMALISED (its integral over n is sigma^2):
!       EN 1991-1-4 (B.2): n S / sigma^2 = 6.8 f / (1 + 10.2 f)^(5/3),
!       von Karman: u 4 f / (1 + 70.8 f^2)^(5/6),
!                   w 4 f (1 + 755.2 f^2) / (1 + 283.2 f^2)^(11/6),
!       f = n L / U; L_u(z) = 300 (max(z, zmin)/200)^(0.67 + 0.05 ln z0) (B.1).
!     Coherence of Davenport: exp(-2 n sqrt((C_y dy)^2 + (C_z dz)^2) / (U1 + U2)),
!     u and w uncorrelated.
!     Forces per unit length (q = rho U^2 / 2, B the width, coefficients and
!     slopes per radian at the mean incidence):
!       D = q B [2 C_D u/U + (C_D' - C_L) w/U]          along the wind
!       L = q B [2 C_L u/U + (C_L' + C_D) w/U]          upwards
!       M = q B^2 [2 C_M u/U + C_M' w/U]                nose-up
!     each row times the amplitude of the aerodynamic admittance chi(K),
!     K = pi n B / U: quasi-steady (1), Sears |S(K)|^2 (Bessel functions, Theodorsen's
!     C(K)) or Liepmann 1 / (1 + 2 pi K).
!     Aeroelastic quasi-steady terms (optional): the motion changes the relative wind
!     (u -> -x_D', w -> -x_L': damping matrix C_ae) and the rotation the incidence
!     (stiffness matrix K_ae = -q B (C_D', C_L', B C_M') theta).
!     Response, modes of unit modal mass: H(w) = [Omega^2 + K_ae - w^2
!     + i w (2 zeta Omega + C_ae)]^-1, S_q = H S_Q H^*, sigma^2 = integral of
!     psi^T S_q psi dn; background: the same with H(0); resonant: the difference;
!     up-crossing rate nu = sqrt(integral n^2 S / integral S); peak factor of
!     EN 1991-1-4 (B.4): k_p = max(sqrt(2 ln(nu T)) + 0.6 / sqrt(2 ln(nu T)), 3).
!     The integrals are taken over ln n by 3-point Gauss-Legendre rules between the
!     breakpoints of bft_grid: a log grid spanning the turbulence plus, at every mode,
!     points matched to the resonance peak.
!
! ----------------------------------------------------------------------
    implicit none
    private
    public :: bft_strip, bft_spectrum, bft_length_u, bft_chi2, bft_grid, bft_response, &
              bft_peak, bft_aeroelastic
!
    real(kind=8), parameter :: pi = 3.141592653589793238d0
!
    type bft_strip
        real(kind=8) :: y = 0.d0, z = 0.d0, l = 0.d0, u = 0.d0
        real(kind=8) :: sig(2) = 0.d0, scale(2) = 0.d0
    end type bft_strip
!
contains
!
! ----------------------------------------------------------------------
!   One-sided spectrum S(n) of component icmp (1 u, 2 w); vkarman: von Karman.
! ----------------------------------------------------------------------
    function bft_spectrum(vkarman, icmp, n, u, sig, scale) result(s)
        logical, intent(in) :: vkarman
        integer(kind=8), intent(in) :: icmp
        real(kind=8), intent(in) :: n, u, sig, scale
        real(kind=8) :: s, f, r
!
        f = n*scale/u
        if (.not. vkarman) then
            r = 6.8d0*f/(1.d0+10.2d0*f)**(5.d0/3.d0)
        else if (icmp .eq. 1) then
            r = 4.d0*f/(1.d0+70.8d0*f*f)**(5.d0/6.d0)
        else
            r = 4.d0*f*(1.d0+755.2d0*f*f)/(1.d0+283.2d0*f*f)**(11.d0/6.d0)
        end if
        s = sig*sig*r/n
    end function bft_spectrum
!
! ----------------------------------------------------------------------
!   Integral length scale of u, EN 1991-1-4 (B.1).
! ----------------------------------------------------------------------
    function bft_length_u(z, z0, zmin) result(lu)
        real(kind=8), intent(in) :: z, z0, zmin
        real(kind=8) :: lu
!
        lu = 300.d0*(max(z, zmin)/200.d0)**(0.67d0+0.05d0*log(z0))
    end function bft_length_u
!
! ----------------------------------------------------------------------
!   Squared aerodynamic admittance at the reduced frequency K = omega b / U
!   (b the half-width): kind 0 quasi-steady, 1 Sears, 2 Liepmann.
! ----------------------------------------------------------------------
    function bft_chi2(kind, k) result(chi2)
        integer(kind=8), intent(in) :: kind
        real(kind=8), intent(in) :: k
        real(kind=8) :: chi2
        complex(kind=8) :: h0, h1, c, s
!
        chi2 = 1.d0
        if (kind .eq. 2) then
            chi2 = 1.d0/(1.d0+2.d0*pi*k)
        else if (kind .eq. 1 .and. k .gt. 0.d0) then
            h0 = cmplx(bessel_j0(k), -bessel_y0(k), kind=8)
            h1 = cmplx(bessel_j1(k), -bessel_y1(k), kind=8)
            c = h1/(h1+(0.d0, 1.d0)*h0)
            s = (bessel_j0(k)-(0.d0, 1.d0)*bessel_j1(k))*c+(0.d0, 1.d0)*bessel_j1(k)
            chi2 = real(s*conjg(s), kind=8)
        end if
    end function bft_chi2
!
! ----------------------------------------------------------------------
!   Breakpoints of the frequency integration: nlog + 1 points log-spaced over
!   [nmin, nmax] and, for every mode, npm points n_i (1 + zeta_i tan(theta)),
!   theta uniform over [-atan(0.9/zeta_i), atan(0.9/zeta_i)] (the resonance
!   peak mapped to a flat integrand); sorted, duplicates removed.
! ----------------------------------------------------------------------
    subroutine bft_grid(nmin, nmax, nlog, npm, freq, zeta, grid)
        real(kind=8), intent(in) :: nmin, nmax, freq(:), zeta(:)
        integer(kind=8), intent(in) :: nlog, npm
        real(kind=8), allocatable, intent(out) :: grid(:)
        real(kind=8), allocatable :: g(:)
        real(kind=8) :: n, z, tm
        integer(kind=8) :: k, i, ng, j
!
        allocate (g(nlog+1+npm*size(freq)))
        ng = 0
        do k = 0, nlog
            ng = ng+1
            g(ng) = nmin*(nmax/nmin)**(dble(k)/dble(nlog))
        end do
        do i = 1, size(freq)
            z = max(zeta(i), 1.d-4)
            tm = atan(0.9d0/z)
            do k = 0, npm-1
                n = freq(i)*(1.d0+z*tan(tm*(2.d0*dble(k)/dble(max(npm-1, 1_8))-1.d0)))
                if (n .gt. nmin .and. n .lt. nmax) then
                    ng = ng+1
                    g(ng) = n
                end if
            end do
        end do
! insertion sort (a few thousand points)
        do k = 2, ng
            n = g(k)
            j = k-1
            do while (j .ge. 1)
                if (g(j) .le. n) exit
                g(j+1) = g(j)
                j = j-1
            end do
            g(j+1) = n
        end do
        j = 1
        do k = 2, ng
            if (g(k) .gt. g(j)*(1.d0+1.d-12)) then
                j = j+1
                g(j) = g(k)
            end if
        end do
        grid = g(1:j)
    end subroutine bft_grid
!
! ----------------------------------------------------------------------
!   The 3 x 2 quasi-steady map (u, w) -> (D, L, M) per unit length.
! ----------------------------------------------------------------------
    function qs_map(rho, b, u, c) result(a)
        real(kind=8), intent(in) :: rho, b, u, c(6)
        real(kind=8) :: a(3, 2), q
!
        q = 0.5d0*rho*u*u
        a(1, 1) = q*b*2.d0*c(1)/u
        a(1, 2) = q*b*(c(4)-c(2))/u
        a(2, 1) = q*b*2.d0*c(2)/u
        a(2, 2) = q*b*(c(5)+c(1))/u
        a(3, 1) = q*b*b*2.d0*c(3)/u
        a(3, 2) = q*b*b*c(6)/u
    end function qs_map
!
! ----------------------------------------------------------------------
!   Aeroelastic modal matrices; c = (C_D, C_L, C_M, C_D', C_L', C_M'),
!   phi(3, m, ns) the modal (drag, lift, rotation) at the strips.
! ----------------------------------------------------------------------
    subroutine bft_aeroelastic(strips, phi, rho, b, c, cae, kae)
        type(bft_strip), intent(in) :: strips(:)
        real(kind=8), intent(in) :: phi(:, :, :), rho, b, c(6)
        real(kind=8), intent(out) :: cae(:, :), kae(:, :)
        real(kind=8) :: a(3, 2), cs(3, 3), ks(3, 3), q
        integer(kind=8) :: s, i, j, m
!
        m = size(phi, 2)
        cae = 0.d0
        kae = 0.d0
        do s = 1, size(strips)
            a = qs_map(rho, b, strips(s)%u, c)
            cs = 0.d0
            cs(:, 1:2) = a
            q = 0.5d0*rho*strips(s)%u**2
            ks = 0.d0
            ks(:, 3) = -q*b*[c(4), c(5), b*c(6)]
            do j = 1, m
                do i = 1, m
                    cae(i, j) = cae(i, j)+strips(s)%l*dot_product(phi(:, i, s), &
                                                                  matmul(cs, phi(:, j, s)))
                    kae(i, j) = kae(i, j)+strips(s)%l*dot_product(phi(:, i, s), &
                                                                  matmul(ks, phi(:, j, s)))
                end do
            end do
        end do
    end subroutine bft_aeroelastic
!
! ----------------------------------------------------------------------
!   Modal force cross-spectral matrix S_Q(n) (m x m).
! ----------------------------------------------------------------------
    subroutine modal_psd(n, strips, phi, rho, b, c, kchi, vkarman, coh, sq)
        real(kind=8), intent(in) :: n, phi(:, :, :), rho, b, c(6), coh(2, 2)
        type(bft_strip), intent(in) :: strips(:)
        integer(kind=8), intent(in) :: kchi
        logical, intent(in) :: vkarman
        real(kind=8), intent(out) :: sq(:, :)
        real(kind=8), allocatable :: g(:, :), sv(:), sm(:, :)
        real(kind=8) :: a(3, 2), chi
        integer(kind=8) :: ns, m, s, t, i, icmp
!
        ns = size(strips)
        m = size(phi, 2)
        allocate (g(m, ns), sv(ns), sm(ns, ns))
        sq = 0.d0
        do icmp = 1, 2
            do s = 1, ns
                a = qs_map(rho, b, strips(s)%u, c)
                chi = sqrt(bft_chi2(kchi, pi*n*b/strips(s)%u))
                do i = 1, m
                    g(i, s) = strips(s)%l*chi*dot_product(phi(:, i, s), a(:, icmp))
                end do
                sv(s) = 0.d0
                if (strips(s)%sig(icmp) .gt. 0.d0) &
                    sv(s) = sqrt(bft_spectrum(vkarman, icmp, n, strips(s)%u, &
                                              strips(s)%sig(icmp), strips(s)%scale(icmp)))
            end do
            do s = 1, ns
                sm(s, s) = sv(s)**2
                do t = s+1, ns
                    sm(s, t) = sv(s)*sv(t)*exp(-2.d0*n* &
                                               hypot(coh(1, icmp)*(strips(s)%y-strips(t)%y), &
                                                     coh(2, icmp)*(strips(s)%z-strips(t)%z))/ &
                                               (strips(s)%u+strips(t)%u))
                    sm(t, s) = sm(s, t)
                end do
            end do
            sq = sq+matmul(g, matmul(sm, transpose(g)))
        end do
        deallocate (g, sv, sm)
    end subroutine modal_psd
!
! ----------------------------------------------------------------------
!   Inverse of a complex matrix (Gauss-Jordan, partial pivoting).
! ----------------------------------------------------------------------
    subroutine cinv(a, ainv, ok)
        complex(kind=8), intent(in) :: a(:, :)
        complex(kind=8), intent(out) :: ainv(:, :)
        logical, intent(out) :: ok
        complex(kind=8), allocatable :: w(:, :), row(:)
        integer(kind=8) :: m, i, k, p
!
        m = size(a, 1)
        allocate (w(m, 2*m), row(2*m))
        w = (0.d0, 0.d0)
        w(:, 1:m) = a
        do i = 1, m
            w(i, m+i) = (1.d0, 0.d0)
        end do
        ok = .true.
        do k = 1, m
            p = k-1+maxloc(abs(w(k:m, k)), 1)
            if (abs(w(p, k)) .eq. 0.d0) then
                ok = .false.
                return
            end if
            if (p .ne. k) then
                row = w(k, :)
                w(k, :) = w(p, :)
                w(p, :) = row
            end if
            w(k, :) = w(k, :)/w(k, k)
            do i = 1, m
                if (i .ne. k) w(i, :) = w(i, :)-w(i, k)*w(k, :)
            end do
        end do
        ainv = w(:, m+1:2*m)
    end subroutine cinv
!
! ----------------------------------------------------------------------
!   Response statistics of the responses psi(m, nr) (unit modal masses):
!   sigma, background sigma_b, up-crossing rate nu.
! ----------------------------------------------------------------------
    subroutine bft_response(grid, om, zeta, cae, kae, strips, phi, rho, b, c, kchi, &
                            vkarman, coh, psi, sig, sigb, nu, ok)
        real(kind=8), intent(in) :: grid(:), om(:), zeta(:), cae(:, :), kae(:, :)
        type(bft_strip), intent(in) :: strips(:)
        real(kind=8), intent(in) :: phi(:, :, :), rho, b, c(6), coh(2, 2), psi(:, :)
        integer(kind=8), intent(in) :: kchi
        logical, intent(in) :: vkarman
        real(kind=8), intent(out) :: sig(:), sigb(:), nu(:)
        logical, intent(out) :: ok
        real(kind=8), allocatable :: sq(:, :), h0(:, :), p1(:), pb1(:)
        real(kind=8), allocatable :: v(:), vb(:), vn(:), hpb(:, :)
        complex(kind=8), allocatable :: d(:, :), h(:, :), hp(:, :)
        real(kind=8) :: n, w, dl
        integer(kind=8) :: m, nr, ig, i, r, ip
        real(kind=8), parameter :: xg(3) = [-sqrt(0.6d0), 0.d0, sqrt(0.6d0)]
        real(kind=8), parameter :: wg(3) = [5.d0/9.d0, 8.d0/9.d0, 5.d0/9.d0]
!
        m = size(om)
        nr = size(psi, 2)
        allocate (sq(m, m), h0(m, m), d(m, m), h(m, m), hp(m, nr), hpb(m, nr))
        allocate (p1(nr), pb1(nr), v(nr), vb(nr), vn(nr))
! static frf
        d = cmplx(kae, 0.d0, kind=8)
        do i = 1, m
            d(i, i) = d(i, i)+om(i)**2
        end do
        call cinv(d, h, ok)
        if (.not. ok) return
        h0 = real(h, kind=8)
        hpb = matmul(transpose(h0), psi)
        v = 0.d0
        vb = 0.d0
        vn = 0.d0
        do ig = 1, size(grid)-1
            dl = log(grid(ig+1)/grid(ig))
            do ip = 1, 3
                n = grid(ig)*exp(0.5d0*dl*(1.d0+xg(ip)))
                w = 2.d0*pi*n
                call modal_psd(n, strips, phi, rho, b, c, kchi, vkarman, coh, sq)
                d = cmplx(kae, w*cae, kind=8)
                do i = 1, m
                    d(i, i) = d(i, i)+cmplx(om(i)**2-w*w, 2.d0*zeta(i)*om(i)*w, kind=8)
                end do
                call cinv(d, h, ok)
                if (.not. ok) return
! psi^T H S_Q H^* psi = (H^T psi)^T S_Q conj(H^T psi), S_Q real symmetric
                hp = matmul(transpose(h), cmplx(psi, 0.d0, kind=8))
                do r = 1, nr
                    p1(r) = real(dot_product(hp(:, r), matmul(sq, hp(:, r))), kind=8)
                    pb1(r) = dot_product(hpb(:, r), matmul(sq, hpb(:, r)))
                end do
                v = v+0.5d0*dl*wg(ip)*n*p1
                vb = vb+0.5d0*dl*wg(ip)*n*pb1
                vn = vn+0.5d0*dl*wg(ip)*n**3*p1
            end do
        end do
        do r = 1, nr
            sig(r) = sqrt(max(v(r), 0.d0))
            sigb(r) = sqrt(max(vb(r), 0.d0))
            nu(r) = 0.d0
            if (v(r) .gt. 0.d0) nu(r) = sqrt(vn(r)/v(r))
        end do
    end subroutine bft_response
!
! ----------------------------------------------------------------------
!   Peak factor of EN 1991-1-4 (B.4).
! ----------------------------------------------------------------------
    function bft_peak(nu, t) result(kp)
        real(kind=8), intent(in) :: nu, t
        real(kind=8) :: kp, x
!
        kp = 3.d0
        if (nu*t .gt. 1.d0) then
            x = sqrt(2.d0*log(nu*t))
            kp = max(x+0.6d0/x, 3.d0)
        end if
    end function bft_peak
!
end module buffet_module
