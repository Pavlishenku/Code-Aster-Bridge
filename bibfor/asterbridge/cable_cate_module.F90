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
module cable_cate_module
!
! Exact elastic catenary span (CABLE_CATENAIRE) under its weight and a distributed load:
! the state of one element, shared by the element routine (te0058) and the post-processing
! of the cables (POST_CABLE).
!
! The weight w acts along -e_z per unit unstrained length; the mesh is the found shape
! under the horizontal tension N_INIT (the tension at the lower end for a vertical chord),
! which gives the unstrained length L0 (cate_init). The distributed load q(s) (FORCE_POUTRE,
! force per unit unstrained length) is given by values (uniform) or by functions, in the
! global frame or in the frame of the mesh chord, times the coefficient coef.
!   - values: uniform total load p = -w e_z + q, elastic catenary (Irvine) in the plane of
!     the chord and of p, e_z' = -p/|p|, w' = |p| (cate_loaded, cate_uniform);
!   - functions: as for beams (te0161), they are evaluated at the current position x(s) of
!     the point (X, Y, Z), with the current chord (DX, DY, DZ), the velocity and the
!     acceleration interpolated between the nodes (VITE_*, ACCE_*) and INST; the load
!     depends on the shape sought. With TYPE_CHARGE='VENT', the function gives the force f
!     of a wind normal to the cable, acting on the current tangent t = N/|N| as
!     q = (|f_n|/|f|) f_n, f_n = f - (f.t) t. The cable equations
!         N' = -p(s, x, N),  x' = N/|N| + N/EA
!     are solved by shooting on N0 (cate_shoot): on each Gauss-Legendre panel, (N, x) at the
!     8 points solve the collocation equations (Lagrange interpolants of p and of x'), by
!     fixed point; the sensitivities to N0 and to the position x1 of the first node solve
!     the linearised equations (dp/dN analytic, dp/dx by central differences of the
!     functions); Newton on N0 closes the chord, panels are doubled until N0 is stable to
!     1e-12. With B, C the sensitivities of x(L0) and A, E those of N(L0) to (N0, x1), the
!     tangent is [[B^-1 C, -B^-1], [E - A B^-1 C, A B^-1]], not symmetric. The functions
!     also depend on the nodal displacements at fixed x, by the chord and, in dynamics, by
!     the nodal velocities and accelerations (dv = cv du, da = ca du, cv and ca from the
!     time scheme): with D, G the sensitivities of x(L0) and N(L0) to these variations, the
!     tangent has the additional term [[B^-1 D], [G - A B^-1 D]].
! cate_profile gives the tension vector and the position at an unstrained arc s.
!
    use cable_module, only: cat_flexibility, cat_l0_of_h, cat_solve, cat_segment, &
                            cat_points, inv3, glx, glw
!
    implicit none
!
    private
#include "jeveux.h"
#include "asterfort/fointe.h"
#include "asterfort/utmess.h"
!
    public :: cate_elem, cate_state, cate_init, cate_frame, cate_uniform, cate_loaded
    public :: cate_profile, cate_shoot, wind_part
!
    real(kind=8), parameter :: tolv = 1.d-10
    integer(kind=8), parameter :: mmax = 64
    character(len=8), parameter :: nompar(13) = (/'X     ', 'Y     ', 'Z     ', 'DX    ', &
                                                  'DY    ', 'DZ    ', 'VITE_X', 'VITE_Y', &
                                                  'VITE_Z', 'ACCE_X', 'ACCE_Y', 'ACCE_Z', &
                                                  'INST  '/)
!
    type cate_elem
! mesh state
        real(kind=8) :: x1m(3) = 0.d0, dm(3) = 0.d0, ez(3) = 0.d0, ehm(3) = 0.d0
        real(kind=8) :: ea = 0.d0, w = 0.d0, h0 = 0.d0, l0 = 0.d0, v0m = 0.d0, dzm = 0.d0
        aster_logical :: lvm = ASTER_FALSE
! distributed load: global values qc, or functions fname; local frame rl; coefficient coef
        aster_logical :: lfunc = ASTER_FALSE, llocal = ASTER_FALSE, lwind = ASTER_FALSE
        real(kind=8) :: qc(3) = 0.d0, inst = 0.d0, rl(3, 3) = 0.d0, coef = 1.d0
        character(len=8) :: fname(3) = '&FOZERO'
! current state for the functions: first node x1c, chord dc, nodal velocities and
! accelerations
        real(kind=8) :: x1c(3) = 0.d0, dc(3) = 0.d0, vit(3, 2) = 0.d0, acc(3, 2) = 0.d0
! derivatives of the velocity and of the acceleration by the displacement (time scheme)
        real(kind=8) :: cv = 0.d0, ca = 0.d0
    end type cate_elem
!
    type cate_state
! kind = 1: closed form along ezl with the load wl; kind = 3: shooting, m panels
        integer(kind=8) :: kind = 1, m = 1
        real(kind=8) :: ezl(3) = 0.d0, wl = 0.d0, n0(3) = 0.d0, ptot(3) = 0.d0
        real(kind=8) :: hh = 0.d0, va = 0.d0, vb = 0.d0, uh(3) = 0.d0, dh(3) = 0.d0, zz = 0.d0
        aster_logical :: vert = ASTER_FALSE
    end type cate_state
!
contains
!
    subroutine split(dd, ezl, ll, zz, uh, vert)
! Horizontal length, rise and horizontal unit vector of the chord dd, e_z' = ezl; vert for
! a vertical chord (then uh is not defined).
        real(kind=8), intent(in) :: dd(3), ezl(3)
        real(kind=8), intent(out) :: ll, zz, uh(3)
        aster_logical, intent(out) :: vert
        zz = dot_product(dd, ezl)
        uh = dd-zz*ezl
        ll = norm2(uh)
        vert = ll .le. tolv*norm2(dd)
        if (norm2(dd) .le. 0.d0) call utmess('F', 'CABLECATE_3')
        if (.not. vert) uh = uh/ll
    end subroutine split
!
    subroutine cate_init(x1, x2, ez, ea, w, h0, el)
! Mesh state of the element of nodes x1, x2: unstrained length from N_INIT = h0.
        real(kind=8), intent(in) :: x1(3), x2(3), ez(3), ea, w, h0
        type(cate_elem), intent(out) :: el
        real(kind=8) :: lm, am
        integer(kind=8) :: ier
        el%x1m = x1
        el%dm = x2-x1
        el%ez = ez
        el%ea = ea
        el%w = w
        el%h0 = h0
        call split(el%dm, ez, lm, el%dzm, el%ehm, el%lvm)
        el%v0m = 0.d0
        if (el%lvm) then
            am = 1.d0+h0/ea
            el%l0 = 2.d0*abs(el%dzm)/(am+sqrt(am*am+2.d0*w*abs(el%dzm)/ea))
        else
            call cat_l0_of_h(lm, el%dzm, h0, w, ea, el%l0, el%v0m, ier)
            if (ier .ne. 0) call utmess('F', 'CABLECATE_4')
        end if
    end subroutine cate_init
!
    subroutine cate_frame(el)
! Local frame of FORCE_POUTRE (N, VY, VZ) on the mesh chord, columns of rl: x along the
! chord, y = e_z x x horizontal (for a vertical chord, the global Y or X axis made
! orthogonal to x), z = x x y.
        type(cate_elem), intent(inout) :: el
        real(kind=8) :: ux(3), uy(3), a(3), ez(3)
        ez = el%ez
        ux = el%dm/norm2(el%dm)
        uy(1) = ez(2)*ux(3)-ez(3)*ux(2)
        uy(2) = ez(3)*ux(1)-ez(1)*ux(3)
        uy(3) = ez(1)*ux(2)-ez(2)*ux(1)
        if (norm2(uy) .le. tolv) then
            a = (/0.d0, 1.d0, 0.d0/)
            if (abs(ux(2)) .gt. 0.9d0) a = (/1.d0, 0.d0, 0.d0/)
            uy = a-dot_product(a, ux)*ux
        end if
        uy = uy/norm2(uy)
        el%rl(:, 1) = ux
        el%rl(:, 2) = uy
        el%rl(1, 3) = ux(2)*uy(3)-ux(3)*uy(2)
        el%rl(2, 3) = ux(3)*uy(1)-ux(1)*uy(3)
        el%rl(3, 3) = ux(1)*uy(2)-ux(2)*uy(1)
        el%llocal = ASTER_TRUE
    end subroutine cate_frame
!
    subroutine cate_uniform(el, ezl, wl, dd, fi, kk, st, ie)
! Catenary of uniform load wl along -ezl spanning the chord dd: internal forces fi, block
! kk of the tangent, state st (tension hh, components va, vb of the tension along ezl at
! the ends); ie = 1 without a taut equilibrium.
        type(cate_elem), intent(in) :: el
        real(kind=8), intent(in) :: ezl(3), wl, dd(3)
        real(kind=8), intent(out) :: fi(6), kk(3, 3)
        type(cate_state), intent(out) :: st
        integer(kind=8), intent(out) :: ie
        real(kind=8) :: ll, zz, uh(3), ut(3), ff(2, 2), det, kh, khz, kz, dh(3), wf, vb
        real(kind=8) :: l0, ea, hh, va
        aster_logical :: vert
        integer(kind=8) :: i, j
        ie = 0
        l0 = el%l0
        ea = el%ea
        st%kind = 1
        st%ezl = ezl
        st%wl = wl
        call split(dd, ezl, ll, zz, uh, vert)
        st%vert = vert
        st%zz = zz
        if (vert) then
! straight cable along ezl: va from the rise, taut if the tension keeps its sign
            hh = 0.d0
            va = ea*(zz-sign(l0, zz))/l0-0.5d0*wl*l0
            vb = va+wl*l0
            if (zz .gt. 0.d0 .and. va .le. 0.d0 .or. zz .lt. 0.d0 .and. vb .ge. 0.d0) then
                ie = 1
                return
            end if
            call cat_flexibility(l0, hh, va, wl, ea, ff)
            kh = 1.d0/ff(1, 1)
            kz = 1.d0/ff(2, 2)
            dh = dd-zz*ezl
            fi(1:3) = -(kh*dh+va*ezl)
            fi(4:6) = kh*dh+vb*ezl
            do j = 1, 3
                do i = 1, 3
                    kk(i, j) = (kz-kh)*ezl(i)*ezl(j)
                end do
                kk(j, j) = kk(j, j)+kh
            end do
            st%dh = dh
        else
            call cat_solve(ll, zz, l0, wl, ea, hh, va, ie)
            if (ie .ne. 0) return
            wf = max(wl, 1.d-9*ea/(l0*l0))
            vb = va+wf*l0
            fi(1:3) = -(hh*uh+va*ezl)
            fi(4:6) = hh*uh+vb*ezl
            call cat_flexibility(l0, hh, va, wf, ea, ff)
            det = ff(1, 1)*ff(2, 2)-ff(1, 2)*ff(2, 1)
            kh = ff(2, 2)/det
            khz = -ff(1, 2)/det
            kz = ff(1, 1)/det
            ut(1) = uh(2)*ezl(3)-uh(3)*ezl(2)
            ut(2) = uh(3)*ezl(1)-uh(1)*ezl(3)
            ut(3) = uh(1)*ezl(2)-uh(2)*ezl(1)
            do j = 1, 3
                do i = 1, 3
                    kk(i, j) = kh*uh(i)*uh(j)+khz*(uh(i)*ezl(j)+ezl(i)*uh(j))+ &
                               kz*ezl(i)*ezl(j)+hh/ll*ut(i)*ut(j)
                end do
            end do
            st%uh = uh
        end if
        st%hh = hh
        st%va = va
        st%vb = vb
        st%n0 = -fi(1:3)
        st%ptot = fi(1:3)+fi(4:6)
        st%ptot = -st%ptot
    end subroutine cate_uniform
!
    subroutine cate_loaded(el, dd, fi, kk, st, ie)
! State under the weight and the distributed load given by values, chord dd: uniform total
! load, closed form.
        type(cate_elem), intent(in) :: el
        real(kind=8), intent(in) :: dd(3)
        real(kind=8), intent(out) :: fi(6), kk(3, 3)
        type(cate_state), intent(out) :: st
        integer(kind=8), intent(out) :: ie
        real(kind=8) :: pm(3), pn, ezl(3)
        pm = el%coef*el%qc-el%w*el%ez
        pn = norm2(pm)
        if (pn .gt. 0.d0) then
            ezl = -pm/pn
        else
            ezl = el%ez
        end if
        call cate_uniform(el, ezl, pn, dd, fi, kk, st, ie)
    end subroutine cate_loaded
!
    subroutine cate_profile(el, st, s, nv, xv)
! Tension vector nv (N(s), the force of the part beyond s on the part before) and position
! xv relative to the first node, at the unstrained arc s of the state st.
        type(cate_elem), intent(in) :: el
        type(cate_state), intent(in) :: st
        real(kind=8), intent(in) :: s
        real(kind=8), intent(out) :: nv(3), xv(3)
        real(kind=8) :: dx, dz, v1, t0, t1, zs
        if (st%kind .eq. 1) then
            nv = st%n0+st%wl*s*st%ezl
            if (st%vert) then
                v1 = st%va+st%wl*s
                zs = sign(s, st%zz)+(st%va*s+0.5d0*st%wl*s*s)/el%ea
                xv = zs*st%ezl+(s/el%l0)*st%dh
            else
                call cat_segment(s, st%hh, st%va, max(st%wl, 1.d-9*el%ea/el%l0**2), el%ea, &
                                 dx, dz, v1, t0, t1)
                xv = dx*st%uh+dz*st%ezl
            end if
        else
            call shoot_profile(el, st, s, nv, xv)
        end if
    end subroutine cate_profile
!
!
    subroutine force_at(el, s, x, f)
! Force q of the functions (times coef, global frame) at the unstrained arc s and the
! current position x; for the wind, the force of a wind normal to the cable
        type(cate_elem), intent(in) :: el
        real(kind=8), intent(in) :: s, x(3)
        real(kind=8), intent(out) :: f(3)
        real(kind=8) :: valpar(13), r
        integer(kind=8) :: ic, ie
        r = s/el%l0
        valpar(1:3) = x
        valpar(4:6) = el%dc
        valpar(7:9) = (1.d0-r)*el%vit(:, 1)+r*el%vit(:, 2)
        valpar(10:12) = (1.d0-r)*el%acc(:, 1)+r*el%acc(:, 2)
        valpar(13) = el%inst
        do ic = 1, 3
            f(ic) = 0.d0
            if (el%fname(ic) .ne. '&FOZERO') then
                call fointe('FM', el%fname(ic), 13_8, nompar, valpar, f(ic), ie)
            end if
        end do
        if (el%llocal) f = matmul(el%rl, f)
        f = el%coef*f
    end subroutine force_at
!
    subroutine wind_part(f, nv, q, jac)
! q = (|f_n|/|f|) f_n, f_n = f - (f.t) t on the tangent t = nv/|nv|, and jac = dq/dnv
        real(kind=8), intent(in) :: f(3), nv(3)
        real(kind=8), intent(out) :: q(3), jac(3, 3)
        real(kind=8) :: fa, a, t(3), ft, fn(3), fna, dqt(3, 3), pt(3, 3)
        integer(kind=8) :: i, j
        q = 0.d0
        jac = 0.d0
        fa = norm2(f)
        a = norm2(nv)
        if (fa .le. 0.d0 .or. a .le. 0.d0) return
        t = nv/a
        ft = dot_product(f, t)
        fn = f-ft*t
        fna = norm2(fn)
        q = (fna/fa)*fn
        if (fna .le. 1.d-14*fa) return
        do j = 1, 3
            do i = 1, 3
                dqt(i, j) = -(ft*fn(i)*fn(j)/fna+fna*t(i)*f(j))/fa
                pt(i, j) = -t(i)*t(j)/a
            end do
            dqt(j, j) = dqt(j, j)-fna*ft/fa
            pt(j, j) = pt(j, j)+1.d0/a
        end do
        jac = matmul(dqt, pt)
    end subroutine wind_part
!
    subroutine load_at(el, s, x, nv, lder, p, jn, jx)
! Total load p = -w e_z + q at the arc s, position x, tension nv; with lder, its
! derivatives jn = dp/dnv (wind) and jx = dp/dx (central differences of the functions)
        type(cate_elem), intent(in) :: el
        real(kind=8), intent(in) :: s, x(3), nv(3)
        aster_logical, intent(in) :: lder
        real(kind=8), intent(out) :: p(3), jn(3, 3), jx(3, 3)
        real(kind=8) :: f(3), q(3), fp(3), fm(3), qp(3), qm(3), jd(3, 3), xd(3), dx
        integer(kind=8) :: j
        call force_at(el, s, x, f)
        jn = 0.d0
        if (el%lwind) then
            call wind_part(f, nv, q, jn)
        else
            q = f
        end if
        p = q-el%w*el%ez
        jx = 0.d0
        if (.not. lder) return
        dx = 1.d-6*max(1.d0, norm2(x))
        do j = 1, 3
            xd = x
            xd(j) = x(j)+dx
            call force_at(el, s, xd, fp)
            xd(j) = x(j)-dx
            call force_at(el, s, xd, fm)
            if (el%lwind) then
                call wind_part(fp, nv, qp, jd)
                call wind_part(fm, nv, qm, jd)
            else
                qp = fp
                qm = fm
            end if
            jx(:, j) = (qp-qm)/(2.d0*dx)
        end do
    end subroutine load_at
!
    subroutine load_nodal(el, s, x, nv, jd)
! Derivative jd (3 x 6) of the load q at the arc s, position x and tension nv, with respect
! to the displacements of the two nodes at fixed x: chord, velocity, acceleration (central
! differences of the functions)
        type(cate_elem), intent(in) :: el
        real(kind=8), intent(in) :: s, x(3), nv(3)
        real(kind=8), intent(out) :: jd(3, 6)
        type(cate_elem) :: ep
        real(kind=8) :: r, jc(3, 3), jv(3, 3), ja(3, 3), h
        integer(kind=8) :: j
        r = s/el%l0
        jv = 0.d0
        ja = 0.d0
        do j = 1, 3
            ep = el
            h = 1.d-6*max(1.d0, norm2(el%dc))
            ep%dc(j) = el%dc(j)+h
            jc(:, j) = load_of(ep)
            ep%dc(j) = el%dc(j)-h
            jc(:, j) = (jc(:, j)-load_of(ep))/(2.d0*h)
            if (el%cv .ne. 0.d0) then
                ep = el
                h = 1.d-6*max(1.d0, norm2(el%vit))
                ep%vit(j, :) = el%vit(j, :)+h
                jv(:, j) = load_of(ep)
                ep%vit(j, :) = el%vit(j, :)-h
                jv(:, j) = (jv(:, j)-load_of(ep))/(2.d0*h)
            end if
            if (el%ca .ne. 0.d0) then
                ep = el
                h = 1.d-6*max(1.d0, norm2(el%acc))
                ep%acc(j, :) = el%acc(j, :)+h
                ja(:, j) = load_of(ep)
                ep%acc(j, :) = el%acc(j, :)-h
                ja(:, j) = (ja(:, j)-load_of(ep))/(2.d0*h)
            end if
        end do
        jv = el%cv*jv+el%ca*ja
        jd(:, 1:3) = (1.d0-r)*jv-jc
        jd(:, 4:6) = r*jv+jc
    contains
        function load_of(ee) result(q)
            type(cate_elem), intent(in) :: ee
            real(kind=8) :: q(3), f(3), dum(3, 3)
            call force_at(ee, s, x, f)
            q = f
            if (ee%lwind) call wind_part(f, nv, q, dum)
        end function load_of
    end subroutine load_nodal
!
    subroutine cumul_matrix(a)
! a(k, i) = int_{-1}^{x_k} l_i, l_i the Lagrange basis on the 8 Gauss-Legendre points x_k
! (8-point rule on [-1, x_k], exact)
        real(kind=8), intent(out) :: a(8, 8)
        integer(kind=8) :: k
        do k = 1, 8
            call basis_integral(glx(k), a(k, :))
        end do
    end subroutine cumul_matrix
!
    subroutine basis_integral(eta, b)
! b(i) = int_{-1}^{eta} l_i
        real(kind=8), intent(in) :: eta
        real(kind=8), intent(out) :: b(8)
        real(kind=8) :: xi, li
        integer(kind=8) :: i, j, l
        b = 0.d0
        do i = 1, 8
            do j = 1, 8
                xi = -1.d0+0.5d0*(eta+1.d0)*(glx(j)+1.d0)
                li = 1.d0
                do l = 1, 8
                    if (l .ne. i) li = li*(xi-glx(l))/(glx(i)-glx(l))
                end do
                b(i) = b(i)+0.5d0*(eta+1.d0)*glw(j)*li
            end do
        end do
    end subroutine basis_integral
!
    subroutine panel(el, sa, h, a, na, xa, lder, nk, xk, pk, gk, jn, jx, ie)
! Collocation on the panel [sa, sa + 2 h] from (na, xa): (nk, xk) at the 8 points solve
!     nk = na - h sum_i a(k, i) p_i,  xk = xa + h sum_i a(k, i) g_i,  g = N/|N| + N/EA,
! by fixed point; loads pk, slopes gk, and with lder the derivatives jn, jx of p
        type(cate_elem), intent(in) :: el
        real(kind=8), intent(in) :: sa, h, a(8, 8), na(3), xa(3)
        aster_logical, intent(in) :: lder
        real(kind=8), intent(inout) :: nk(3, 8), xk(3, 8)
        real(kind=8), intent(out) :: pk(3, 8), gk(3, 8), jn(3, 3, 8), jx(3, 3, 8)
        integer(kind=8), intent(out) :: ie
        real(kind=8) :: nn(3, 8), xx(3, 8), dev, sk(8), r
        integer(kind=8) :: it, k, i
        ie = 0
        sk = sa+h*(glx+1.d0)
        do it = 1, 200
            do k = 1, 8
                call load_at(el, sk(k), xk(:, k), nk(:, k), ASTER_FALSE, pk(:, k), jn(:, :, k), &
                             jx(:, :, k))
                r = norm2(nk(:, k))
                if (r .le. 0.d0) then
                    ie = 1
                    return
                end if
                gk(:, k) = nk(:, k)/r+nk(:, k)/el%ea
            end do
            dev = 0.d0
            do k = 1, 8
                nn(:, k) = na
                xx(:, k) = xa
                do i = 1, 8
                    nn(:, k) = nn(:, k)-h*a(k, i)*pk(:, i)
                    xx(:, k) = xx(:, k)+h*a(k, i)*gk(:, i)
                end do
                dev = max(dev, norm2(nn(:, k)-nk(:, k))/norm2(na), norm2(xx(:, k)-xk(:, k))/h)
            end do
            nk = nn
            xk = xx
            if (dev .le. 1.d-14) then
                do k = 1, 8
                    call load_at(el, sk(k), xk(:, k), nk(:, k), lder, pk(:, k), jn(:, :, k), &
                                 jx(:, :, k))
                    r = norm2(nk(:, k))
                    gk(:, k) = nk(:, k)/r+nk(:, k)/el%ea
                end do
                return
            end if
        end do
        ie = 1
    end subroutine panel
!
    subroutine shoot(el, m, n0, phi, ss, ne, ie)
! From the start tension n0 and the current first node x1c, on m panels: chord error
! phi = x(L0) - x1c - dc, sensitivities ss (6 x 12) of (N(L0), x(L0)) to (n0, x1c) and to
! the displacements of the two nodes at fixed x (load_nodal), end tension ne
        type(cate_elem), intent(in) :: el
        integer(kind=8), intent(in) :: m
        real(kind=8), intent(in) :: n0(3)
        real(kind=8), intent(out) :: phi(3), ss(6, 12), ne(3)
        integer(kind=8), intent(out) :: ie
        real(kind=8) :: a(8, 8), h, sa, na(3), xa(3), nk(3, 8), xk(3, 8), pk(3, 8), gk(3, 8)
        real(kind=8) :: jn(3, 3, 8), jx(3, 3, 8), gg(3, 3, 8), mm(48, 48), bb(48, 12), u(3), r
        real(kind=8) :: sn(3, 12), sx(3, 12), dn(3, 12), dx(3, 12), jd(3, 6, 8)
        integer(kind=8) :: j, k, i, l, c, rn, rx
        call cumul_matrix(a)
        h = 0.5d0*el%l0/m
        na = n0
        xa = el%x1c
        sn = 0.d0
        sx = 0.d0
        do i = 1, 3
            sn(i, i) = 1.d0
            sx(i, i+3) = 1.d0
        end do
        do j = 1, m
            sa = 2.d0*h*(j-1)
            do k = 1, 8
                nk(:, k) = na
                xk(:, k) = xa+h*(glx(k)+1.d0)*na/norm2(na)
            end do
            call panel(el, sa, h, a, na, xa, ASTER_TRUE, nk, xk, pk, gk, jn, jx, ie)
            if (ie .ne. 0) return
            do k = 1, 8
                r = norm2(nk(:, k))
                u = nk(:, k)/r
                do c = 1, 3
                    do l = 1, 3
                        gg(l, c, k) = -u(l)*u(c)/r
                    end do
                    gg(c, c, k) = gg(c, c, k)+1.d0/r+1.d0/el%ea
                end do
                call load_nodal(el, sa+h*(glx(k)+1.d0), xk(:, k), nk(:, k), jd(:, :, k))
            end do
! linearised collocation: unknowns (dN_k, dx_k), rows 6 (k - 1) + 1:3 (N), + 4:6 (x)
            mm = 0.d0
            do k = 1, 8
                rn = 6*(k-1)
                rx = rn+3
                do i = 1, 8
                    do c = 1, 3
                        do l = 1, 3
                            mm(rn+l, 6*(i-1)+c) = h*a(k, i)*jn(l, c, i)
                            mm(rn+l, 6*(i-1)+3+c) = h*a(k, i)*jx(l, c, i)
                            mm(rx+l, 6*(i-1)+c) = -h*a(k, i)*gg(l, c, i)
                        end do
                    end do
                end do
                do l = 1, 6
                    mm(rn+l, rn+l) = mm(rn+l, rn+l)+1.d0
                end do
                bb(rn+1:rn+3, :) = sn
                bb(rx+1:rx+3, :) = sx
                do i = 1, 8
                    bb(rn+1:rn+3, 7:12) = bb(rn+1:rn+3, 7:12)-h*a(k, i)*jd(:, :, i)
                end do
            end do
            call gauss_solve(48_8, 12_8, mm, bb, ie)
            if (ie .ne. 0) return
            dn = sn
            dx = sx
            ne = na
            do k = 1, 8
                rn = 6*(k-1)
                dn = dn-h*glw(k)*(matmul(jn(:, :, k), bb(rn+1:rn+3, :))+ &
                                  matmul(jx(:, :, k), bb(rn+4:rn+6, :)))
                dn(:, 7:12) = dn(:, 7:12)-h*glw(k)*jd(:, :, k)
                dx = dx+h*glw(k)*matmul(gg(:, :, k), bb(rn+1:rn+3, :))
                ne = ne-h*glw(k)*pk(:, k)
                xa = xa+h*glw(k)*gk(:, k)
            end do
            na = ne
            sn = dn
            sx = dx
        end do
        phi = xa-el%x1c-el%dc
        ss(1:3, :) = sn
        ss(4:6, :) = sx
    end subroutine shoot
!
    subroutine cate_shoot(el, dd, fi, kk, st, ie)
! State under the weight and the load of the functions of el (times coef), chord dd (el%dc,
! from the current first node el%x1c): internal forces fi, tangent kk (6 x 6, not
! symmetric), state st (kind 3)
        type(cate_elem), intent(in) :: el
        real(kind=8), intent(in) :: dd(3)
        real(kind=8), intent(out) :: fi(6), kk(6, 6)
        type(cate_state), intent(out) :: st
        integer(kind=8), intent(out) :: ie
        real(kind=8) :: pm(3), pn, ezl(3), n0(3), n0p(3), phi(3), ss(6, 12), ne(3), k3(3, 3)
        real(kind=8) :: bi(3, 3), jn(3, 3), jx(3, 3), r0, r, lam, nt(3), dn(3), ref, pw(3)
        real(kind=8) :: sp(8), wp(8), xs(3), dum(3, 3), dn0(3, 6)
        integer(kind=8) :: m, k, it, ls
        ie = 0
! start: catenary under the mean load on the straight current chord
        call cat_points(el%l0, 1_8, sp, wp)
        pm = 0.d0
        do k = 1, 8
            xs = el%x1c+(sp(k)/el%l0)*dd
            call load_at(el, sp(k), xs, dd, ASTER_FALSE, pw, jn, jx)
            pm = pm+wp(k)*pw
        end do
        pm = pm/el%l0
        pn = norm2(pm)
        ezl = el%ez
        if (pn .gt. 0.d0) ezl = -pm/pn
        call cate_uniform(el, ezl, pn, dd, fi, k3, st, ie)
        if (ie .ne. 0) return
        n0 = -fi(1:3)
        ref = max(norm2(dd), el%l0)
        m = 1
        do while (.true.)
            n0p = n0
            call shoot(el, m, n0, phi, ss, ne, ie)
            if (ie .ne. 0) return
            r0 = norm2(phi)
            do it = 1, 60
                if (r0 .le. 1.d-13*ref) exit
                call inv3(ss(4:6, 1:3), bi)
                dn = matmul(bi, phi)
                lam = 1.d0
                r = r0
                do ls = 1, 40
                    nt = n0-lam*dn
                    call shoot(el, m, nt, phi, ss, ne, ie)
                    if (ie .eq. 0) then
                        r = norm2(phi)
                        if (r .lt. r0) exit
                    end if
                    lam = 0.5d0*lam
                end do
                if (ie .ne. 0 .or. r .ge. r0) then
                    ie = 1
                    return
                end if
                n0 = nt
                r0 = r
            end do
            if (r0 .gt. 1.d-13*ref) then
                ie = 1
                return
            end if
            if (m .gt. 1 .and. norm2(n0-n0p) .le. 1.d-12*norm2(n0)) exit
            if (m .ge. mmax) then
                ie = 1
                return
            end if
            m = 2*m
        end do
! tangent: dN0 = B^-1 (dx2 - C dx1 - D du), dNe = A dN0 + E dx1 + G du
        call inv3(ss(4:6, 1:3), bi)
        dum = matmul(bi, ss(4:6, 4:6))
        fi(1:3) = -n0
        fi(4:6) = ne
        kk(1:3, 1:3) = dum
        kk(1:3, 4:6) = -bi
        kk(4:6, 1:3) = ss(1:3, 4:6)-matmul(ss(1:3, 1:3), dum)
        kk(4:6, 4:6) = matmul(ss(1:3, 1:3), bi)
        dn0 = -matmul(bi, ss(4:6, 7:12))
        kk(1:3, :) = kk(1:3, :)-dn0
        kk(4:6, :) = kk(4:6, :)+matmul(ss(1:3, 1:3), dn0)+ss(1:3, 7:12)
        st%kind = 3
        st%m = m
        st%n0 = n0
        st%ptot = n0-ne
    end subroutine cate_shoot
!
    subroutine shoot_profile(el, st, s, nv, xv)
! Tension vector and position relative to the first node at the unstrained arc s of the
! state st: the panels are solved again from N0 up to the panel of s, the last one
! evaluated at s with the Lagrange interpolants of p and of x'
        type(cate_elem), intent(in) :: el
        type(cate_state), intent(in) :: st
        real(kind=8), intent(in) :: s
        real(kind=8), intent(out) :: nv(3), xv(3)
        real(kind=8) :: a(8, 8), h, na(3), xa(3), nk(3, 8), xk(3, 8), pk(3, 8), gk(3, 8)
        real(kind=8) :: jn(3, 3, 8), jx(3, 3, 8), b(8), eta, sa
        integer(kind=8) :: j, k, i, jp, ie, m
        m = st%m
        call cumul_matrix(a)
        h = 0.5d0*el%l0/m
        jp = min(m, int(s/(2.d0*h))+1)
        na = st%n0
        xa = el%x1c
        do j = 1, jp
            sa = 2.d0*h*(j-1)
            do k = 1, 8
                nk(:, k) = na
                xk(:, k) = xa+h*(glx(k)+1.d0)*na/norm2(na)
            end do
            call panel(el, sa, h, a, na, xa, ASTER_FALSE, nk, xk, pk, gk, jn, jx, ie)
            if (ie .ne. 0) call utmess('F', 'CABLECATE_7')
            if (j .lt. jp) then
                do k = 1, 8
                    na = na-h*glw(k)*pk(:, k)
                    xa = xa+h*glw(k)*gk(:, k)
                end do
            end if
        end do
        sa = 2.d0*h*(jp-1)
        eta = (s-sa)/h-1.d0
        call basis_integral(eta, b)
        nv = na
        xv = xa-el%x1c
        do i = 1, 8
            nv = nv-h*b(i)*pk(:, i)
            xv = xv+h*b(i)*gk(:, i)
        end do
    end subroutine shoot_profile
!
    subroutine gauss_solve(n, nr, a, b, ie)
! Solution of a x = b (n x n, nr right-hand sides) by Gaussian elimination with partial
! pivoting; x overwrites b
        integer(kind=8), intent(in) :: n, nr
        real(kind=8), intent(inout) :: a(n, n), b(n, nr)
        integer(kind=8), intent(out) :: ie
        real(kind=8) :: piv, tr(n), trb(nr), fac
        integer(kind=8) :: i, j, ip
        ie = 0
        do j = 1, n
            ip = j-1+maxloc(abs(a(j:n, j)), 1)
            piv = a(ip, j)
            if (abs(piv) .le. 0.d0) then
                ie = 1
                return
            end if
            if (ip .ne. j) then
                tr = a(j, :)
                a(j, :) = a(ip, :)
                a(ip, :) = tr
                trb = b(j, :)
                b(j, :) = b(ip, :)
                b(ip, :) = trb
            end if
            do i = j+1, n
                fac = a(i, j)/piv
                if (fac .eq. 0.d0) cycle
                a(i, j:n) = a(i, j:n)-fac*a(j, j:n)
                b(i, :) = b(i, :)-fac*b(j, :)
            end do
        end do
        do j = n, 1, -1
            b(j, :) = (b(j, :)-matmul(a(j, j+1:n), b(j+1:n, :)))/a(j, j)
        end do
    end subroutine gauss_solve
!
end module cable_cate_module
