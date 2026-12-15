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

module cable_module
! ----------------------------------------------------------------------
!
!     Elastic catenary (Irvine, Cable Structures, 1981): a cable of axial
!     rigidity EA and weight w per unit UNSTRAINED length, in a vertical
!     plane (x horizontal, z up), Hooke's law on the unstrained length.
!
!     Lagrangian coordinate s along the unstrained length from the left end
!     of a segment. The tension vector T t (t: unit tangent towards
!     increasing s) has a constant horizontal component H > 0 and a vertical
!     component V(s) = V0 + w s (negative where the cable descends).
!     Integrating dx/ds = H/T + H/EA and dz/ds = V/T + V/EA, T = sqrt(H2+V2):
!
!       dx(s) = H s/EA + H s G asinh(A)/A,  A = w s G,
!               G = (1 + Q)/(T0 + T1),  Q = (T0 T1 - V0 V1)/H2
!       dz(s) = (V0 s + w s2/2)/EA + s (V0 + V1)/(T0 + T1)
!
!     (the cancellation-free forms of (H/w)[asinh(V1/H) - asinh(V0/H)] and
!     (T1 - T0)/w; they hold for w = 0). When V0 V1 > 0, Q is evaluated as
!     (V0**2 + V1**2 + H**2)/(T0 T1 + V0 V1), which stays exact as H -> 0: the
!     formulas then hold down to H = 0 (a vertical cable, dx = 0). The
!     flexibility uses the same cancellation-free forms (log1p of the ratio of
!     the asinh arguments, difference of the direction cosines).
!
!     General distributed load (force-based formulation, Ai, Nishioka and
!     Okumura, JSCE 260, 1977): p(s) per unit unstrained length in any
!     direction, the tension vector is N(s) = N0 - P(s), P(s) the integral
!     of p from 0 to s, and the chord d = x2 - x1 closes
!       Phi(N0) = int_0^L0 [N/|N| + N/EA] ds - d = 0,
!     with the symmetric flexibility
!       Q = dPhi/dN0 = int_0^L0 [I/EA + (I - n n^T)/|N|] ds,  n = N/|N|.
!     The integrals are evaluated by Gauss-Legendre (8 points) on m equal
!     panels; P at the points is integrated exactly for a load polynomial of
!     degree 7 on each panel.
!
! ----------------------------------------------------------------------
    implicit none
    private
    public :: cat_segment, cat_unstrained, cat_march, cat_flexibility, cat_solve, cat_l0_of_h
    public :: cat_points, cat_cumul, cat_general, inv3, glx, glw
!
! Gauss-Legendre, 8 points on [-1, 1]
    real(kind=8), parameter :: glx(8) = (/-0.9602898564975362317d0, -0.7966664774136267396d0, &
                                          -0.5255324099163289858d0, -0.1834346424956498049d0, &
                                          0.1834346424956498049d0, 0.5255324099163289858d0, &
                                          0.7966664774136267396d0, 0.9602898564975362317d0/)
    real(kind=8), parameter :: glw(8) = (/0.1012285362903762591d0, 0.2223810344533744706d0, &
                                          0.3137066458778872873d0, 0.3626837833783619830d0, &
                                          0.3626837833783619830d0, 0.3137066458778872873d0, &
                                          0.2223810344533744706d0, 0.1012285362903762591d0/)
!
contains
!
    function asinhc(a) result(r)
! asinh(a)/a, 1 at a = 0
        real(kind=8), intent(in) :: a
        real(kind=8) :: r
        if (abs(a) .lt. 1.d-4) then
            r = 1.d0-a*a/6.d0+3.d0*a**4/40.d0
        else
            r = log(a+sqrt(1.d0+a*a))/a
        end if
    end function asinhc
!
    function log1pc(a) result(r)
! log(1 + a)/a, 1 at a = 0, a > -1 (Goldberg's correction of log(1 + a))
        real(kind=8), intent(in) :: a
        real(kind=8) :: r, u
        u = 1.d0+a
        if (u .eq. 1.d0) then
            r = 1.d0
        else
            r = log(u)/(u-1.d0)
        end if
    end function log1pc
!
    subroutine cat_segment(s, h, v0, w, ea, dx, dz, v1, t0, t1)
! Projections dx, dz of a segment of unstrained length s; end forces.
        real(kind=8), intent(in) :: s, h, v0, w, ea
        real(kind=8), intent(out) :: dx, dz, v1, t0, t1
        real(kind=8) :: g, a
        v1 = v0+w*s
        t0 = sqrt(h*h+v0*v0)
        t1 = sqrt(h*h+v1*v1)
        if (v0*v1 .gt. 0.d0) then
            g = (1.d0+(v0*v0+v1*v1+h*h)/(t0*t1+v0*v1))/(t0+t1)
        else
            g = (1.d0+(t0*t1-v0*v1)/(h*h))/(t0+t1)
        end if
        a = w*s*g
        dx = h*s/ea+h*s*g*asinhc(a)
        dz = (v0*s+0.5d0*w*s*s)/ea+s*(v0+v1)/(t0+t1)
    end subroutine cat_segment
!
    subroutine cat_unstrained(dx, h, v0, w, ea, s, ier)
! Unstrained length s of the segment whose horizontal projection is dx > 0.
! dx(s) is increasing (d dx/ds = H/T(s) + H/EA > 0) and s <= ... : Newton
! safeguarded by a bracket; ier = 1 if it does not converge.
        real(kind=8), intent(in) :: dx, h, v0, w, ea
        real(kind=8), intent(out) :: s
        integer(kind=8), intent(out) :: ier
        real(kind=8) :: lo, hi, fx, dz, v1, t0, t1, ds, sn
        integer(kind=8) :: it
        ier = 0
! dx(s) <= s (1 + H/EA): lower bound
        lo = dx/(1.d0+h/ea)
        hi = max(lo, dx)
        do it = 1, 200
            call cat_segment(hi, h, v0, w, ea, fx, dz, v1, t0, t1)
            if (fx .ge. dx) exit
            lo = hi
            hi = 2.d0*hi
        end do
        s = 0.5d0*(lo+hi)
        do it = 1, 200
            call cat_segment(s, h, v0, w, ea, fx, dz, v1, t0, t1)
            if (fx .lt. dx) then
                lo = s
            else
                hi = s
            end if
            ds = (dx-fx)/(h/t1+h/ea)
            sn = s+ds
            if (sn .le. lo .or. sn .ge. hi) sn = 0.5d0*(lo+hi)
            if (abs(sn-s) .le. 1.d-15*max(s, dx)) then
                s = sn
                return
            end if
            s = sn
            if (hi-lo .le. 1.d-15*hi) return
        end do
        ier = 1
    end subroutine cat_unstrained
!
    subroutine cat_march(n, x, za, p, w, ea, h, v0, z, l0, vl, vr, ier)
! Funicular through the nodes of abscissas x(1..n) (increasing), starting at
! (x(1), za) with the horizontal force h and the vertical component v0 of
! T t at the left end; p(i) is the downward point load at node i (vertical
! hanger), p(1) and p(n) unused. Returns the node elevations z, the
! unstrained length l0(i) of segment i (nodes i, i+1), and the vertical
! components of T t at the left (vl) and right (vr) end of each segment.
        integer(kind=8), intent(in) :: n
        real(kind=8), intent(in) :: x(n), za, p(n), w, ea, h, v0
        real(kind=8), intent(out) :: z(n), l0(n-1), vl(n-1), vr(n-1)
        integer(kind=8), intent(out) :: ier
        real(kind=8) :: v, dx, dz, v1, t0, t1
        integer(kind=8) :: i
        ier = 0
        z(1) = za
        v = v0
        do i = 1, n-1
            vl(i) = v
            call cat_unstrained(x(i+1)-x(i), h, v, w, ea, l0(i), ier)
            if (ier .ne. 0) return
            call cat_segment(l0(i), h, v, w, ea, dx, dz, v1, t0, t1)
            z(i+1) = z(i)+dz
            vr(i) = v1
            if (i .lt. n-1) v = v1+p(i+1)
        end do
    end subroutine cat_march
!
    subroutine cat_flexibility(s, h, v0, w, ea, f)
! Derivatives of the projections (dx, dz) of a segment of unstrained length
! s with respect to (H, V0) (Irvine): f(1, :) = d dx / d(H, V0),
! f(2, :) = d dz / d(H, V0):
!   f11 = [asinh(V1/H) - asinh(V0/H)]/w - c/w + s/EA,  c = V1/T1 - V0/T0,
!   f12 = f21 = (H/T1 - H/T0)/w,  f22 = c/w + s/EA.
! Where V keeps its sign, asinh(V1/H) - asinh(V0/H) = log(1 + w s r) and c is
! written without difference, so that f holds for w = 0 and down to H = 0;
! where V changes sign (then w > 0 and H > 0) the direct forms are exact.
        real(kind=8), intent(in) :: s, h, v0, w, ea
        real(kind=8), intent(out) :: f(2, 2)
        real(kind=8) :: v1, t0, t1, r, la, cw, m
        v1 = v0+w*s
        t0 = sqrt(h*h+v0*v0)
        t1 = sqrt(h*h+v1*v1)
        m = (v0+v1)/(t0+t1)
        if (v0 .ge. 0.d0 .and. v1 .ge. 0.d0) then
            r = (1.d0+m)/(v0+t0)
            la = s*r*log1pc(w*s*r)
        else if (v0 .le. 0.d0 .and. v1 .le. 0.d0) then
            r = (1.d0-m)/(t1-v1)
            la = s*r*log1pc(w*s*r)
        else
            la = (asinh(v1/h)-asinh(v0/h))/w
        end if
        if (v0*v1 .gt. 0.d0) then
            cw = h*h*s*(v0+v1)/(t0*t1*(v1*t0+v0*t1))
        else
            cw = (v1/t1-v0/t0)/w
        end if
        f(1, 1) = la-cw+s/ea
        f(1, 2) = -h*s*m/(t0*t1)
        f(2, 1) = f(1, 2)
        f(2, 2) = cw+s/ea
    end subroutine cat_flexibility
!
    subroutine cat_solve(dx, dz, s, w, ea, h, v0, ier)
! Tension (H, V0) at the left end of the segment of unstrained length s
! spanning (dx > 0, dz): Newton on the projections with the analytic
! flexibility, damped so that H stays positive. ier = 1 without
! convergence. w is floored to 1e-9 EA / s**2.
        real(kind=8), intent(in) :: dx, dz, s, w, ea
        real(kind=8), intent(out) :: h, v0
        integer(kind=8), intent(out) :: ier
        real(kind=8) :: wf, ch, t0, sag, ref, gx, gz, v1, ta, tb, f(2, 2), det, dh, dv, lam
        real(kind=8) :: ex, ez
        integer(kind=8) :: it
        ier = 0
        wf = max(w, 1.d-9*ea/(s*s))
        ch = sqrt(dx*dx+dz*dz)
        if (s .le. ch) then
            t0 = max(ea*(ch-s)/s, wf*dx/8.d0, 1.d-6*ea)
            h = max(t0*dx/ch, 1.d-8*wf*s)
            v0 = t0*dz/ch-0.5d0*wf*s
        else
            sag = sqrt(max(1.d-12, 3.d0*dx*(s-ch)/8.d0))
            h = max(wf*dx*dx/(8.d0*sag), 1.d-8*wf*s)
            v0 = wf*s*(dz/(2.d0*ch)-0.5d0)
        end if
        ref = max(dx, abs(dz), s)
        do it = 1, 200
            call cat_segment(s, h, v0, wf, ea, gx, gz, v1, ta, tb)
            ex = gx-dx
            ez = gz-dz
            if (abs(ex)+abs(ez) .lt. max(1.d-13*ref, 8.d0*epsilon(1.d0)*(ta+tb)/wf)) return
            call cat_flexibility(s, h, v0, wf, ea, f)
            det = f(1, 1)*f(2, 2)-f(1, 2)*f(2, 1)
            if (abs(det) .le. 1.d-300) exit
            dh = -(f(2, 2)*ex-f(1, 2)*ez)/det
            dv = -(-f(2, 1)*ex+f(1, 1)*ez)/det
            lam = 1.d0
            do while (h+lam*dh .le. 0.d0)
                lam = 0.5d0*lam
            end do
            h = h+lam*dh
            v0 = v0+lam*dv
        end do
        ier = 1
    end subroutine cat_solve
!
    subroutine cat_l0_of_h(dx, dz, h, w, ea, s, v0, ier)
! Unstrained length s and vertical component v0 at the left end of the
! segment spanning (dx > 0, dz) under the horizontal tension h: Newton on
! (V0, s) with d dx/ds = H/T1 + H/EA, d dz/ds = V1/T1 + V1/EA.
        real(kind=8), intent(in) :: dx, dz, h, w, ea
        real(kind=8), intent(out) :: s, v0
        integer(kind=8), intent(out) :: ier
        real(kind=8) :: ch, gx, gz, v1, ta, tb, f(2, 2), jx(2, 2), det, ds, dv, lam, ref, wf
        real(kind=8) :: ex, ez
        integer(kind=8) :: it
        ier = 0
        ch = sqrt(dx*dx+dz*dz)
        wf = max(w, 1.d-9*ea/(ch*ch))
        s = ch*(1.d0+(wf*dx)**2/(24.d0*h*h))/(1.d0+h*ch/(dx*ea))
        v0 = h*dz/dx-0.5d0*wf*s
        ref = max(dx, abs(dz))
        do it = 1, 200
            call cat_segment(s, h, v0, wf, ea, gx, gz, v1, ta, tb)
            ex = gx-dx
            ez = gz-dz
            if (abs(ex)+abs(ez) .lt. max(1.d-13*ref, 8.d0*epsilon(1.d0)*(ta+tb)/wf)) return
            call cat_flexibility(s, h, v0, wf, ea, f)
            jx(1, 1) = f(1, 2)
            jx(2, 1) = f(2, 2)
            jx(1, 2) = h/tb+h/ea
            jx(2, 2) = v1/tb+v1/ea
            det = jx(1, 1)*jx(2, 2)-jx(1, 2)*jx(2, 1)
            if (abs(det) .le. 1.d-300) exit
            dv = -(jx(2, 2)*ex-jx(1, 2)*ez)/det
            ds = -(-jx(2, 1)*ex+jx(1, 1)*ez)/det
            lam = 1.d0
            do while (s+lam*ds .le. 0.d0)
                lam = 0.5d0*lam
            end do
            s = s+lam*ds
            v0 = v0+lam*dv
        end do
        ier = 1
    end subroutine cat_l0_of_h
!
    subroutine cat_points(l0, m, s, ws)
! Abscissas s(8 m) and weights ws(8 m) of the Gauss-Legendre rule on m equal
! panels of [0, l0].
        real(kind=8), intent(in) :: l0
        integer(kind=8), intent(in) :: m
        real(kind=8), intent(out) :: s(8*m), ws(8*m)
        real(kind=8) :: h
        integer(kind=8) :: j, k
        h = 0.5d0*l0/m
        do j = 1, m
            do k = 1, 8
                s(8*(j-1)+k) = (2*j-1)*h+h*glx(k)
                ws(8*(j-1)+k) = h*glw(k)
            end do
        end do
    end subroutine cat_points
!
    subroutine cat_cumul(l0, m, p, pk, ptot)
! Cumulated load P(s) = int_0^s p at the points of cat_points, from the
! values p(3, 8 m) at those points (Lagrange interpolation of p on each
! panel, integrated exactly), and its total ptot = P(l0).
        real(kind=8), intent(in) :: l0
        integer(kind=8), intent(in) :: m
        real(kind=8), intent(in) :: p(3, 8*m)
        real(kind=8), intent(out) :: pk(3, 8*m), ptot(3)
        real(kind=8) :: a(8, 8), h, eta, li
        integer(kind=8) :: i, j, k, l, jj
! a(k, i) = int_{-1}^{x_k} l_i, by the 8-point rule on [-1, x_k] (exact)
        a = 0.d0
        do k = 1, 8
            do i = 1, 8
                do jj = 1, 8
                    eta = -1.d0+0.5d0*(glx(k)+1.d0)*(glx(jj)+1.d0)
                    li = 1.d0
                    do l = 1, 8
                        if (l .ne. i) li = li*(eta-glx(l))/(glx(i)-glx(l))
                    end do
                    a(k, i) = a(k, i)+0.5d0*(glx(k)+1.d0)*glw(jj)*li
                end do
            end do
        end do
        h = 0.5d0*l0/m
        ptot = 0.d0
        do j = 1, m
            do k = 1, 8
                pk(:, 8*(j-1)+k) = ptot
                do i = 1, 8
                    pk(:, 8*(j-1)+k) = pk(:, 8*(j-1)+k)+h*a(k, i)*p(:, 8*(j-1)+i)
                end do
            end do
            do i = 1, 8
                ptot = ptot+h*glw(i)*p(:, 8*(j-1)+i)
            end do
        end do
    end subroutine cat_cumul
!
    subroutine cat_general(np, ws, pk, d, ea, n0, q, ier)
! Tension vector n0 at the start of the cable spanning the chord d under the
! cumulated load pk(3, np) at the quadrature points (weights ws): damped
! Newton on Phi(n0) = 0 from the given n0, with the flexibility q at the
! solution. ier = 1 without convergence or if the tension vanishes.
        integer(kind=8), intent(in) :: np
        real(kind=8), intent(in) :: ws(np), pk(3, np), d(3), ea
        real(kind=8), intent(inout) :: n0(3)
        real(kind=8), intent(out) :: q(3, 3)
        integer(kind=8), intent(out) :: ier
        real(kind=8) :: phi(3), dn(3), nt(3), qi(3, 3), r0, r, lam, ref
        integer(kind=8) :: it, ls
        ref = max(norm2(d), sum(ws))
        call resid(n0, phi, q, ier)
        if (ier .ne. 0) return
        r0 = norm2(phi)
        do it = 1, 100
            if (r0 .le. 1.d-13*ref) return
            call inv3(q, qi)
            dn = matmul(qi, phi)
            lam = 1.d0
            do ls = 1, 40
                nt = n0-lam*dn
                call resid(nt, phi, qi, ier)
                if (ier .eq. 0) then
                    r = norm2(phi)
                    if (r .lt. r0) exit
                end if
                lam = 0.5d0*lam
            end do
            if (ier .ne. 0 .or. r .ge. r0) then
                ier = 1
                return
            end if
            n0 = nt
            q = qi
            r0 = r
        end do
        ier = 1
    contains
        subroutine resid(nn, ph, qq, ie)
            real(kind=8), intent(in) :: nn(3)
            real(kind=8), intent(out) :: ph(3), qq(3, 3)
            integer(kind=8), intent(out) :: ie
            real(kind=8) :: t(3), a, u(3)
            integer(kind=8) :: k, i
            ie = 0
            ph = -d
            qq = 0.d0
            do k = 1, np
                t = nn-pk(:, k)
                a = norm2(t)
                if (a .le. 0.d0) then
                    ie = 1
                    return
                end if
                u = t/a
                ph = ph+ws(k)*(u+t/ea)
                do i = 1, 3
                    qq(:, i) = qq(:, i)-ws(k)*u*u(i)/a
                    qq(i, i) = qq(i, i)+ws(k)*(1.d0/ea+1.d0/a)
                end do
            end do
        end subroutine resid
    end subroutine cat_general
!
    subroutine inv3(a, b)
! Inverse of a 3x3 matrix (cofactors)
        real(kind=8), intent(in) :: a(3, 3)
        real(kind=8), intent(out) :: b(3, 3)
        real(kind=8) :: det
        b(1, 1) = a(2, 2)*a(3, 3)-a(2, 3)*a(3, 2)
        b(1, 2) = a(1, 3)*a(3, 2)-a(1, 2)*a(3, 3)
        b(1, 3) = a(1, 2)*a(2, 3)-a(1, 3)*a(2, 2)
        b(2, 1) = a(2, 3)*a(3, 1)-a(2, 1)*a(3, 3)
        b(2, 2) = a(1, 1)*a(3, 3)-a(1, 3)*a(3, 1)
        b(2, 3) = a(1, 3)*a(2, 1)-a(1, 1)*a(2, 3)
        b(3, 1) = a(2, 1)*a(3, 2)-a(2, 2)*a(3, 1)
        b(3, 2) = a(1, 2)*a(3, 1)-a(1, 1)*a(3, 2)
        b(3, 3) = a(1, 1)*a(2, 2)-a(1, 2)*a(2, 1)
        det = a(1, 1)*b(1, 1)+a(1, 2)*b(2, 1)+a(1, 3)*b(3, 1)
        b = b/det
    end subroutine inv3
!
end module cable_module
