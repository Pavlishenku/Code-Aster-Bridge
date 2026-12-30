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

module barre_module
! ----------------------------------------------------------------------
!
!     Straight beam of length L under span loads, in its local axes (x
!     along the beam from node 1, y, z the principal axes): exact internal
!     forces and displacements at any abscissa, Euler-Bernoulli or
!     Timoshenko (shear flexibilities alpha_y / (G A), alpha_z / (G A), as
!     the elements POU_D_E and POU_D_T). The section is constant or varies
!     as in the elements (ptka02, fun1, fun2: a property P varies as
!     (P1^(1/n) + (P2^(1/n) - P1^(1/n)) x / L)^n):
!       - AFFINE (tvar = 1, the height along z linear): A, IZ and the shear
!         areas n = 1, IY and JX n = 3;
!       - HOMOTHETIQUE (tvar = 2, all dimensions linear): A and the shear
!         areas n = 2, IY, IZ and JX n = 4.
!
!     Loads, in local axes, component k = 1..6 (FX, FY, FZ, MX, MY, MZ):
!       - concentrated (kind 1) at x = xa, value q(1);
!       - distributed (kind 2) on [xa, xb], quadratic, values q(1:3) at
!         xa, (xa + xb) / 2 and xb.
!
!     Sign convention (that of code_aster's beam internal forces): with
!     F1 the force and moment applied to the beam at node 1, the internal
!     forces S = (N, VY, VZ, MT, MFY, MFZ) at x are the force and moment
!     exerted on the part [0, x] by the part beyond x, so that S(0) = -F1:
!       N   = -F1x - Qx          VY  = -F1y - Qy        VZ = -F1z - Qz
!       MT  = -M1x - Qmx
!       MFY = -(M1y + x F1z + Bz + Qmy)
!       MFZ = -(M1z - x F1y - By + Qmz)
!     with Q the resultant of the loads on [0, x] and B = int (x - s) q ds
!     its moment arm term. Kinematics: theta_y = -w' + gamma_z,
!     theta_z = v' - gamma_y, curvatures MFY / EIy = theta_y',
!     MFZ / EIz = theta_z', gamma = alpha V / (G A).
!
!     The integrals are exact for a constant section: the loads are
!     integrated by 3-point Gauss rules (polynomials of degree <= 3), the
!     internal forces (degree <= 4) by 4-point Gauss rules on each interval
!     between load ends. For a variable section, the interval is cut into
!     nsubv sub-intervals (smooth rational integrands, relative error
!     below 1e-13 for a ratio of the end inertias up to 16).
!
!     A concentrated load at xa counts at x when xa < x - tol, or when
!     xa <= tol (a load at node 1): the values are left limits, except at
!     x = 0 where they are right limits.
!
!     Non-uniform torsion (Vlasov, element POU_D_TGV, eiw > 0, constant
!     section): with phi = theta' (GRX), B = EIw phi' (bimoment, BX) and T
!     the torque about the shear centre, the equilibrium GJ phi - EIw phi''
!     = T(x) is solved with the end values phi(0) = gw1, phi(L) = gw2 (the
!     element dofs GRX, zero for the fixed-end solution) by its Green
!     function, k = sqrt(GJ / EIw):
!       phi(x) = phi_h(x) + int_0^L G(x, s) T(s) ds / EIw,
!       G = sinh(k x<) sinh(k (L - x>)) / (k sinh(k L)),
!     and the twist follows from the integral of the equilibrium:
!       theta(x) = theta(0) + int_0^x T / GJ + (B(x) - B(0)) / GJ.
!     The kernels are written with exp(-k |x - s|) and 1 - exp(-y) (no
!     overflow at large k L, no cancellation at small k L); the integrals
!     use 4-point Gauss rules on sub-intervals of length at most 1 / (4 k),
!     cut at x and at the load ends (relative error below 1e-12).
!
! ----------------------------------------------------------------------
    implicit none
    private
    public :: bar_forces, bar_state, bar_fixed_end, bar_end_force, bar_clamped
!
    type, public :: bar_section
        real(kind=8) :: l = 0.d0
        real(kind=8) :: ea = 0.d0, gj = 0.d0, eiy = 0.d0, eiz = 0.d0
! shear flexibilities alpha_y / (G A), alpha_z / (G A); zero for Euler
        real(kind=8) :: fsy = 0.d0, fsz = 0.d0
! area and second moments of the section
        real(kind=8) :: a = 0.d0, iy = 0.d0, iz = 0.d0
! density, thermal expansion coefficient, uniform axial initial strain
! (thermal strain of the element: added to the kinematics by bar_state only)
        real(kind=8) :: rho = 0.d0, alpha = 0.d0, eth = 0.d0
! variable section (tvar 1 AFFINE, 2 HOMOTHETIQUE): the values at node 2
! (those above are at node 1)
        integer(kind=8) :: tvar = 0
        real(kind=8) :: ea2 = 0.d0, gj2 = 0.d0, eiy2 = 0.d0, eiz2 = 0.d0
        real(kind=8) :: fsy2 = 0.d0, fsz2 = 0.d0, a2 = 0.d0, iy2 = 0.d0, iz2 = 0.d0
! shear centre from the centroid in the local axes (-EY, -EZ of CARA_ELEM)
        real(kind=8) :: ey = 0.d0, ez = 0.d0
! warping stiffness E Iw (POU_D_TGV, zero otherwise) and the rates of twist
! theta' at the nodes (state of the element, zero for the fixed-end solution)
        real(kind=8) :: eiw = 0.d0, gw1 = 0.d0, gw2 = 0.d0
    end type bar_section
    integer(kind=8), parameter :: nsubv = 32
!
    real(kind=8), parameter :: g3x(3) = (/-0.7745966692414834d0, 0.d0, 0.7745966692414834d0/)
    real(kind=8), parameter :: g3w(3) = (/0.5555555555555556d0, 0.8888888888888888d0, &
                                          0.5555555555555556d0/)
    real(kind=8), parameter :: g4x(4) = (/-0.8611363115940526d0, -0.3399810435848563d0, &
                                          0.3399810435848563d0, 0.8611363115940526d0/)
    real(kind=8), parameter :: g4w(4) = (/0.3478548451374538d0, 0.6521451548625461d0, &
                                          0.6521451548625461d0, 0.3478548451374538d0/)
!
contains
!
! Quadratic load through (xa, q1), ((xa+xb)/2, q2), (xb, q3) at s
    function qval(xa, xb, q, s) result(v)
        real(kind=8), intent(in) :: xa, xb, q(3), s
        real(kind=8) :: v, t
        t = (s-xa)/(xb-xa)
        v = q(1)*2.d0*(t-0.5d0)*(t-1.d0)-q(2)*4.d0*t*(t-1.d0)+q(3)*2.d0*t*(t-0.5d0)
    end function qval
!
! Resultants of the loads of component k on [0, x]: r0 = int q, r1 = int (x - s) q
    subroutine load_res(nl, lkind, lcmp, xa, xb, q, k, x, tol, r0, r1)
        integer(kind=8), intent(in) :: nl, lkind(nl), lcmp(nl), k
        real(kind=8), intent(in) :: xa(nl), xb(nl), q(3, nl), x, tol
        real(kind=8), intent(out) :: r0, r1
        integer(kind=8) :: il, ig
        real(kind=8) :: c, h, s, v
        r0 = 0.d0
        r1 = 0.d0
        do il = 1, nl
            if (lcmp(il) .ne. k) cycle
            if (lkind(il) .eq. 1) then
                if (xa(il) .lt. x-tol .or. xa(il) .le. tol) then
                    r0 = r0+q(1, il)
                    r1 = r1+(x-xa(il))*q(1, il)
                end if
            else
                if (x .le. xa(il)) cycle
                c = min(x, xb(il))
                h = 0.5d0*(c-xa(il))
                do ig = 1, 3
                    s = xa(il)+h*(1.d0+g3x(ig))
                    v = g3w(ig)*h*qval(xa(il), xb(il), q(:, il), s)
                    r0 = r0+v
                    r1 = r1+(x-s)*v
                end do
            end if
        end do
    end subroutine load_res
!
! Internal forces S(x) for the force F1 at node 1 and the loads
    subroutine bar_forces(nl, lkind, lcmp, xa, xb, q, f1, x, tol, s)
        integer(kind=8), intent(in) :: nl, lkind(nl), lcmp(nl)
        real(kind=8), intent(in) :: xa(nl), xb(nl), q(3, nl), f1(6), x, tol
        real(kind=8), intent(out) :: s(6)
        real(kind=8) :: r0(6), r1(6)
        integer(kind=8) :: k
        do k = 1, 6
            call load_res(nl, lkind, lcmp, xa, xb, q, k, x, tol, r0(k), r1(k))
        end do
        s(1) = -f1(1)-r0(1)
        s(2) = -f1(2)-r0(2)
        s(3) = -f1(3)-r0(3)
        s(4) = -f1(4)-r0(4)
        s(5) = -(f1(5)+x*f1(3)+r1(3)+r0(5))
        s(6) = -(f1(6)-x*f1(2)-r1(2)+r0(6))
    end subroutine bar_forces
!
! Internal forces s and local displacements d = (u, v, w, rx, ry, rz) at x,
! from the force f1 and the displacement d1 at node 1
! (with warping, optional: the rate of twist grx and the bimoment bx at x)
    subroutine bar_state(sec, nl, lkind, lcmp, xa, xb, q, f1, d1, x, s, d, grx, bx)
        type(bar_section), intent(in) :: sec
        integer(kind=8), intent(in) :: nl, lkind(nl), lcmp(nl)
        real(kind=8), intent(in) :: xa(nl), xb(nl), q(3, nl), f1(6), d1(6), x
        real(kind=8), intent(out) :: s(6), d(6)
        real(kind=8), intent(out), optional :: grx, bx
        real(kind=8) :: tol, cut(2*nl+2), a, b, h, t, w, st(6), i0(6), i1(6), fl(6), ds(3)
        real(kind=8) :: phi, bxx, bx0
        integer(kind=8) :: nc, il, ic, ig, is, nsub
        tol = 1.d-10*sec%l
        call bar_forces(nl, lkind, lcmp, xa, xb, q, f1, x, tol, s)
! integration intervals: [0, x] cut at the load ends
        nc = 1
        cut(1) = 0.d0
        do il = 1, nl
            if (xa(il) .gt. tol .and. xa(il) .lt. x-tol) then
                nc = nc+1
                cut(nc) = xa(il)
            end if
            if (lkind(il) .eq. 2 .and. xb(il) .gt. tol .and. xb(il) .lt. x-tol) then
                nc = nc+1
                cut(nc) = xb(il)
            end if
        end do
        nc = nc+1
        cut(nc) = x
        call sort(nc, cut)
! flexibilities: 1 / EA, shear, 1 / GJ, 1 / EIy, 1 / EIz (sections)
        nsub = 1
        if (sec%tvar .ne. 0) nsub = nsubv
        i0 = 0.d0
        i1 = 0.d0
        do ic = 1, nc-1
            if (cut(ic+1)-cut(ic) .le. tol) cycle
            do is = 1, nsub
                a = cut(ic)+(cut(ic+1)-cut(ic))*dble(is-1)/dble(nsub)
                b = cut(ic)+(cut(ic+1)-cut(ic))*dble(is)/dble(nsub)
                h = 0.5d0*(b-a)
                do ig = 1, 4
                    t = a+h*(1.d0+g4x(ig))
                    w = g4w(ig)*h
                    call bar_forces(nl, lkind, lcmp, xa, xb, q, f1, t, tol, st)
! torsion about the shear centre
                    st(4) = st(4)+sec%ez*st(2)-sec%ey*st(3)
                    call bar_flex(sec, t, fl)
                    i0 = i0+w*st*fl
                    i1 = i1+w*(x-t)*st*fl
                end do
            end do
        end do
! transverse displacements of the shear centre line
        ds(2) = d1(2)-sec%ez*d1(4)
        ds(3) = d1(3)+sec%ey*d1(4)
        d(1) = d1(1)+i0(1)+sec%eth*x
        d(4) = d1(4)+i0(4)
        if (sec%eiw .gt. 0.d0) then
            call warp_state(sec, nl, lkind, lcmp, xa, xb, q, f1, x, phi, bxx, bx0)
            d(4) = d(4)+(bxx-bx0)/sec%gj
            if (present(grx)) grx = phi
            if (present(bx)) bx = bxx
        else
            if (present(grx)) then
                call bar_flex(sec, x, fl)
                grx = (s(4)+sec%ez*s(2)-sec%ey*s(3))*fl(4)
            end if
            if (present(bx)) bx = 0.d0
        end if
        d(5) = d1(5)+i0(5)
        d(6) = d1(6)+i0(6)
        d(2) = ds(2)+x*d1(6)+i1(6)+i0(2)+sec%ez*d(4)
        d(3) = ds(3)-x*d1(5)-i1(5)+i0(3)-sec%ey*d(4)
    end subroutine bar_state
!
! Non-uniform torsion (sec%eiw > 0) at x: rate of twist phi, bimoment bx
! at x and b0 at node 1, for the force f1 at node 1, the loads and the end
! rates of twist sec%gw1, sec%gw2
    subroutine warp_state(sec, nl, lkind, lcmp, xa, xb, q, f1, x, phi, bx, b0)
        type(bar_section), intent(in) :: sec
        integer(kind=8), intent(in) :: nl, lkind(nl), lcmp(nl)
        real(kind=8), intent(in) :: xa(nl), xb(nl), q(3, nl), f1(6), x
        real(kind=8), intent(out) :: phi, bx, b0
        real(kind=8) :: tol, cut(2*nl+3), k, xl, ol, a, b, h, t, w, st(6), tc, g, gx, g0x
        real(kind=8) :: ip, ib, ib0
        integer(kind=8) :: nc, il, ic, ig, is, nsub
        xl = sec%l
        tol = 1.d-10*xl
        k = sqrt(sec%gj/sec%eiw)
        ol = om(2.d0*k*xl)
! cuts of [0, L]: x and the load ends
        nc = 2
        cut(1) = 0.d0
        cut(2) = xl
        if (x .gt. tol .and. x .lt. xl-tol) then
            nc = nc+1
            cut(nc) = x
        end if
        do il = 1, nl
            if (xa(il) .gt. tol .and. xa(il) .lt. xl-tol) then
                nc = nc+1
                cut(nc) = xa(il)
            end if
            if (lkind(il) .eq. 2 .and. xb(il) .gt. tol .and. xb(il) .lt. xl-tol) then
                nc = nc+1
                cut(nc) = xb(il)
            end if
        end do
        call sort(nc, cut)
        ip = 0.d0
        ib = 0.d0
        ib0 = 0.d0
        do ic = 1, nc-1
            if (cut(ic+1)-cut(ic) .le. tol) cycle
            nsub = max(1_8, min(100000_8, ceiling(4.d0*k*(cut(ic+1)-cut(ic)), kind=8)))
            do is = 1, nsub
                a = cut(ic)+(cut(ic+1)-cut(ic))*dble(is-1)/dble(nsub)
                b = cut(ic)+(cut(ic+1)-cut(ic))*dble(is)/dble(nsub)
                h = 0.5d0*(b-a)
                do ig = 1, 4
                    t = a+h*(1.d0+g4x(ig))
                    w = g4w(ig)*h
                    call bar_forces(nl, lkind, lcmp, xa, xb, q, f1, t, tol, st)
                    tc = st(4)+sec%ez*st(2)-sec%ey*st(3)
                    call green(k, xl, ol, 0.d0, t, g, g0x)
                    call green(k, xl, ol, x, t, g, gx)
                    ip = ip+w*g*tc
                    ib = ib+w*gx*tc
                    ib0 = ib0+w*g0x*tc
                end do
            end do
        end do
! homogeneous part: phi(0) = gw1, phi(L) = gw2
        phi = (sec%gw1*exp(-k*x)*om(2.d0*k*(xl-x))+sec%gw2*exp(-k*(xl-x))*om(2.d0*k*x))/ol
        bx = sec%eiw*k*(-sec%gw1*exp(-k*x)*(2.d0-om(2.d0*k*(xl-x)))+ &
                        sec%gw2*exp(-k*(xl-x))*(2.d0-om(2.d0*k*x)))/ol
        b0 = sec%eiw*k*(-sec%gw1*(2.d0-om(2.d0*k*xl))+sec%gw2*exp(-k*xl)*2.d0)/ol
        phi = phi+ip/sec%eiw
        bx = bx+ib
        b0 = b0+ib0
    end subroutine warp_state
!
! Green function of phi'' - k^2 phi = -f (phi(0) = phi(L) = 0) and its
! derivative in x, at (x, s); ol = 1 - exp(-2 k L)
    subroutine green(k, xl, ol, x, s, g, gx)
        real(kind=8), intent(in) :: k, xl, ol, x, s
        real(kind=8), intent(out) :: g, gx
        real(kind=8) :: e
        if (s .le. x) then
            e = exp(-k*(x-s))
            g = e*(om(2.d0*k*s)/(2.d0*k))*om(2.d0*k*(xl-x))/ol
            gx = -e*om(2.d0*k*s)*(2.d0-om(2.d0*k*(xl-x)))/(2.d0*ol)
        else
            e = exp(-k*(s-x))
            g = e*(om(2.d0*k*x)/(2.d0*k))*om(2.d0*k*(xl-s))/ol
            gx = e*(2.d0-om(2.d0*k*x))*om(2.d0*k*(xl-s))/(2.d0*ol)
        end if
    end subroutine green
!
! 1 - exp(-y), y >= 0, without cancellation
    function om(y) result(v)
        real(kind=8), intent(in) :: y
        real(kind=8) :: v
        if (y .lt. 1.d-3) then
            v = y*(1.d0-0.5d0*y*(1.d0-y/3.d0*(1.d0-0.25d0*y*(1.d0-0.2d0*y))))
        else
            v = 1.d0-exp(-y)
        end if
    end function om
!
! Flexibilities of the section at x, components (N, VY, VZ, MT, MFY, MFZ):
! 1 / EA, shear flexibilities, 1 / GJ, 1 / EIy, 1 / EIz.
    subroutine bar_flex(sec, x, fl)
        type(bar_section), intent(in) :: sec
        real(kind=8), intent(in) :: x
        real(kind=8), intent(out) :: fl(6)
        real(kind=8) :: t
        integer(kind=8) :: na, ny, nz, nj
        if (sec%tvar .eq. 0) then
            fl = (/1.d0/sec%ea, sec%fsy, sec%fsz, 1.d0/sec%gj, 1.d0/sec%eiy, 1.d0/sec%eiz/)
            return
        end if
        t = x/sec%l
        if (sec%tvar .eq. 1) then
            na = 1
            ny = 3
            nz = 1
            nj = 3
        else
            na = 2
            ny = 4
            nz = 4
            nj = 4
        end if
        fl(1) = 1.d0/law(sec%ea, sec%ea2, na, t)
        fl(2) = 0.d0
        if (sec%fsy .gt. 0.d0) fl(2) = 1.d0/law(1.d0/sec%fsy, 1.d0/sec%fsy2, na, t)
        fl(3) = 0.d0
        if (sec%fsz .gt. 0.d0) fl(3) = 1.d0/law(1.d0/sec%fsz, 1.d0/sec%fsz2, na, t)
        fl(4) = 1.d0/law(sec%gj, sec%gj2, nj, t)
        fl(5) = 1.d0/law(sec%eiy, sec%eiy2, ny, t)
        fl(6) = 1.d0/law(sec%eiz, sec%eiz2, nz, t)
    end subroutine bar_flex
!
! Property of end values p1, p2 at the relative abscissa t, the n-th root
! varying linearly.
    function law(p1, p2, n, t) result(p)
        real(kind=8), intent(in) :: p1, p2, t
        integer(kind=8), intent(in) :: n
        real(kind=8) :: p, r1, r2
        r1 = p1**(1.d0/dble(n))
        r2 = p2**(1.d0/dble(n))
        p = (r1+(r2-r1)*t)**n
    end function law
!
! Fixed-end forces: the force f1 at node 1 and f2 at node 2 applied to the
! beam by its clamped ends under the loads (the equivalent nodal loads
! are -f1 and -f2). ier = 1 if the flexibility matrix is singular.
! With warping (sec%eiw > 0) the ends are also clamped in warping (theta' = 0)
! and fb, optional, gets the bimoments applied at node 1 and node 2 (-B(0),
! B(L), the opposites of the equivalent nodal bimoments).
    subroutine bar_fixed_end(sec0, nl, lkind, lcmp, xa, xb, q, f1, f2, ier, fb)
        type(bar_section), intent(in) :: sec0
        integer(kind=8), intent(in) :: nl, lkind(nl), lcmp(nl)
        real(kind=8), intent(in) :: xa(nl), xb(nl), q(3, nl)
        real(kind=8), intent(out) :: f1(6), f2(6)
        integer(kind=8), intent(out) :: ier
        real(kind=8), intent(out), optional :: fb(2)
        type(bar_section) :: sec
        real(kind=8) :: g(6, 6), rhs(6), e(6), z(6), s(6), d(6), tol, phi, b
        integer(kind=8) :: j, il, idum(1)
        real(kind=8) :: rdum(3, 1), xdum(1)
        sec = sec0
        sec%gw1 = 0.d0
        sec%gw2 = 0.d0
        if (present(fb)) fb = 0.d0
        z = 0.d0
        idum = 0
        rdum = 0.d0
        xdum = 0.d0
        do j = 1, 6
            e = 0.d0
            e(j) = 1.d0
            call bar_state(sec, 0_8, idum, idum, xdum, xdum, rdum, e, z, sec%l, s, d)
            g(:, j) = d
        end do
        call bar_state(sec, nl, lkind, lcmp, xa, xb, q, z, z, sec%l, s, d)
        rhs = -d
        call solve6(g, rhs, ier)
        if (ier .ne. 0) return
        f1 = rhs
! node 2: the internal force at L (left limit) less the loads at node 2
        tol = 1.d-10*sec%l
        call bar_state(sec, nl, lkind, lcmp, xa, xb, q, f1, z, sec%l, s, d, phi, b)
        f2 = s
        do il = 1, nl
            if (lkind(il) .eq. 1 .and. xa(il) .ge. sec%l-tol .and. xa(il) .gt. tol) then
                f2(lcmp(il)) = f2(lcmp(il))-q(1, il)
            end if
        end do
        if (present(fb) .and. sec%eiw .gt. 0.d0) then
            fb(2) = b
            call bar_state(sec, nl, lkind, lcmp, xa, xb, q, f1, z, 0.d0, s, d, phi, b)
            fb(1) = -b
        end if
    end subroutine bar_fixed_end
!
! Unloaded beam with the end displacements d1, d2 (local axes): the force f1
! applied at node 1. ier = 1 if the flexibility matrix is singular.
! (with warping, the end rates of twist are those of sec, sec%gw1 and sec%gw2)
    subroutine bar_end_force(sec, d1, d2, f1, ier)
        type(bar_section), intent(in) :: sec
        real(kind=8), intent(in) :: d1(6), d2(6)
        real(kind=8), intent(out) :: f1(6)
        integer(kind=8), intent(out) :: ier
        type(bar_section) :: sec0
        real(kind=8) :: g(6, 6), e(6), z(6), s(6), d(6)
        integer(kind=8) :: j, idum(1)
        real(kind=8) :: rdum(3, 1), xdum(1)
        sec0 = sec
        sec0%gw1 = 0.d0
        sec0%gw2 = 0.d0
        z = 0.d0
        idum = 0
        rdum = 0.d0
        xdum = 0.d0
        do j = 1, 6
            e = 0.d0
            e(j) = 1.d0
            call bar_state(sec0, 0_8, idum, idum, xdum, xdum, rdum, e, z, sec%l, s, d)
            g(:, j) = d
        end do
        call bar_state(sec, 0_8, idum, idum, xdum, xdum, rdum, z, d1, sec%l, s, d)
        f1 = d2-d
        call solve6(g, f1, ier)
    end subroutine bar_end_force
!
! Beam clamped at both ends under a concentrated force q (local, components
! 1 to 3) at xa: internal forces s at xs. A load at xa = xs is beyond the
! section (right limit) unless xs = 0 (load at the clamp of node 1).
    subroutine bar_clamped(sec, xa, q, xs, s, ier)
        type(bar_section), intent(in) :: sec
        real(kind=8), intent(in) :: xa, q(3), xs
        real(kind=8), intent(out) :: s(6)
        integer(kind=8), intent(out) :: ier
        integer(kind=8) :: lkind(3), lcmp(3), k
        real(kind=8) :: xl(3), ql(3, 3), f1(6), f2(6), z(6), d(6)
        z = 0.d0
        do k = 1, 3
            lkind(k) = 1
            lcmp(k) = k
            xl(k) = xa
            ql(:, k) = 0.d0
            ql(1, k) = q(k)
        end do
        call bar_fixed_end(sec, 3_8, lkind, lcmp, xl, xl, ql, f1, f2, ier)
        s = 0.d0
        if (ier .ne. 0) return
        call bar_state(sec, 3_8, lkind, lcmp, xl, xl, ql, f1, z, xs, s, d)
    end subroutine bar_clamped
!
    subroutine solve6(a, b, ier)
        real(kind=8), intent(inout) :: a(6, 6), b(6)
        integer(kind=8), intent(out) :: ier
        integer(kind=8) :: i, j, p
        real(kind=8) :: r(6), f, amax
        ier = 0
        amax = maxval(abs(a))
        do i = 1, 6
            p = i-1+maxloc(abs(a(i:6, i)), 1)
            if (abs(a(p, i)) .le. 1.d-14*amax) then
                ier = 1
                return
            end if
            if (p .ne. i) then
                r = a(i, :)
                a(i, :) = a(p, :)
                a(p, :) = r
                f = b(i)
                b(i) = b(p)
                b(p) = f
            end if
            do j = i+1, 6
                f = a(j, i)/a(i, i)
                a(j, i:6) = a(j, i:6)-f*a(i, i:6)
                b(j) = b(j)-f*b(i)
            end do
        end do
        do i = 6, 1, -1
            b(i) = (b(i)-dot_product(a(i, i+1:6), b(i+1:6)))/a(i, i)
        end do
    end subroutine solve6
!
    subroutine sort(n, v)
        integer(kind=8), intent(in) :: n
        real(kind=8), intent(inout) :: v(n)
        integer(kind=8) :: i, j
        real(kind=8) :: t
        do i = 2, n
            t = v(i)
            j = i-1
            do while (j .ge. 1)
                if (v(j) .le. t) exit
                v(j+1) = v(j)
                j = j-1
            end do
            v(j+1) = t
        end do
    end subroutine sort
!
end module barre_module
