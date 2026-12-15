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
module poutre_courbe_module
!
! Beam element on a circular arc (modelisation POU_COURBE, cell SEG3), by the
! flexibility method with exact integrals.
!
! Geometry: the arc of circle through the end nodes 1, 2 and the middle node 3
! (a straight segment when the three nodes are aligned). The middle node only
! defines the arc and carries no degree of freedom. Arc length s in [0, L].
!
! Local axes at s: those of the chord (alpha, beta of the chord and the angle
! gamma of AFFE_CARA_ELEM / ORIENTATION, as for a straight beam) rotated about
! the normal n of the plane of the arc by the angle phi(s) - Theta / 2, so that
! x is the tangent; at mid-arc the axes are those of the chord.
!
! Internal forces S(s) = (force, moment about x(s)), global axes: those exerted
! on the part [0, s] by the part beyond s (code_aster's sign convention: the
! nodal force at node 2 of the element). With P2 the force and moment applied
! at node 2 and q the distributed loads:
!     S(s) = J(s) P2 + S0(s),   J(s) = [[I, 0], [skew(x2 - x(s)), I]]
!     S0(s) = int_s^L [q_f ; (x(t) - x(s)) x q_f + q_m] dt
! Complementary energy: generalised strains e = Cl S_loc + e0 in local axes,
! Cl the compliance of the section (1/EA, AY/GA, AZ/GA, 1/GJ, 1/EIy, 1/EIz,
! the torque taken about the shear centre), e0 the initial strains (thermal,
! PRE_EPSI). Node 2 relative to node 1 clamped:
!     delta2 = F P2 + int_0^L J^T L6 (Cl L6^T S0 + e0) ds,
!     F = int_0^L J^T C J ds,  C = L6 Cl L6^T,  L6 = diag(Lam, Lam)
! Stiffness: K = G K22 G^T, K22 = F^-1, G = [-T^T ; I], T the rigid transport
! of the motion of node 1 to node 2. The integrals are computed by composite
! Gauss-Legendre rules of 16 points on arcs of at most pi / 16: the integrands
! are trigonometric polynomials (circle) or polynomials (straight), rational
! for a homothetic section, so that the results are exact to the rounding
! error. The load integrals S0 are nested rules.
!
! Mass: consistent, with the exact static shape functions of the element
! (displacement field of the unloaded element for given nodal displacements),
! translational inertia rho A and rotary inertia rho (Iy + Iz, Iy, Iz).
!
    implicit none
    private
!
#include "asterf_types.h"
#include "asterfort/fointe.h"
#include "asterfort/matrot.h"
#include "asterfort/angvx.h"
#include "asterfort/utmess.h"
!
    public :: pco_elem, pco_load, pco_init, pco_point, pco_rigi, pco_loadvec, pco_state
    public :: pco_mass, pco_disp, pco_quad, pco_compl, pco_initstrain, pco_flex, pco_section
    public :: pco_loaded, pco_shape, pco_project, pco_add_point, pco_add_seg, pco_station
    public :: pco_add_func
!
    real(kind=8), parameter :: pi = 3.14159265358979323846d0
    integer(kind=8), parameter :: ngl = 16
!
    type pco_elem
!       nodes 1, 2 (ends) and 3 (middle)
        real(kind=8) :: x1(3) = 0.d0, x2(3) = 0.d0, x3(3) = 0.d0
        aster_logical :: curved = ASTER_FALSE
!       circle: centre, radius, normal, axes e1 (to node 1), e2 = n x e1, angle
        real(kind=8) :: cen(3) = 0.d0, rad = 0.d0, nrm(3) = 0.d0
        real(kind=8) :: e1(3) = 0.d0, e2(3) = 0.d0, theta = 0.d0
!       arc length, arc abscissa of node 3
        real(kind=8) :: leng = 0.d0, s3 = 0.d0
!       local axes of the chord (columns x, y, z)
        real(kind=8) :: lamc(3, 3) = 0.d0
!       material
        real(kind=8) :: young = 0.d0, shear = 0.d0, rho = 0.d0
!       section at nodes 1 and 2: A, IY, IZ, AY, AZ, EY, EZ, JX
        real(kind=8) :: sec1(8) = 0.d0, sec2(8) = 0.d0
!       variation (TVAR of CARA_ELEM): 0 constant, 1 AFFINE, 2 HOMOTHETIQUE
        integer(kind=8) :: tvar = 0
!       section type (TSEC): 0 general, 1 rectangle, 2 circle, and its
!       dimensions at nodes 1 and 2: HY, HZ, EPY, EPZ or R, EP
        integer(kind=8) :: tsec = 0
        real(kind=8) :: geo1(4) = 0.d0, geo2(4) = 0.d0
!       number of sub-arcs of the composite rules
        integer(kind=8) :: nsub = 1
    end type pco_elem
!
!   distributed loads per unit arc length, summed
    type pco_load
!       gravity: acceleration vector (g times the direction)
        aster_logical :: lgrav = ASTER_FALSE
        real(kind=8) :: grav(3) = 0.d0
!       real values (FX, FY, FZ, MX, MY, MZ), local axes if lrloc
        aster_logical :: lreal = ASTER_FALSE, lrloc = ASTER_FALSE
        real(kind=8) :: q(6) = 0.d0
!       functions of X, Y, Z, DX, DY, DZ, VITE_*, ACCE_*, INST (as the straight
!       beams: point of the arc, chord, zero velocity and acceleration)
        aster_logical :: lfunc = ASTER_FALSE, lfloc = ASTER_FALSE, linst = ASTER_FALSE
        character(len=8) :: fname(6) = ' '
        real(kind=8) :: inst = 0.d0
!       inertia: -rho (A, I) N(s) acc, with the static shape functions N of the
!       element (stiffness k22, g)
        aster_logical :: ldyn = ASTER_FALSE
        real(kind=8) :: acc(12) = 0.d0, k22(6, 6) = 0.d0, g(12, 6) = 0.d0
!       loads inside the element (CALC_CHAR_BARRE, POST_BARRE), arc abscissa from
!       node 1: npt point forces and moments ptv(:, i) at pts(i); nsg distributed
!       loads of the component sgc(i) on [sga(i), sgb(i)], quadratic through
!       sgv(1:3, i) at both ends and the middle. Axes ptr(i), sgr(i): 1 local axes
!       of the arc at the point, 2 global axes, 3 global axes per unit length
!       projected on the plane normal to the axis of the component
        integer(kind=8) :: npt = 0, nsg = 0
        real(kind=8), allocatable :: pts(:), ptv(:, :), sga(:), sgb(:), sgv(:, :)
        integer(kind=8), allocatable :: sgc(:), ptr(:), sgr(:)
!       further FORCE_POUTRE by functions (POST_BARRE: several loads of the
!       analysis), names fxn(1:6, i), multiplier fxc(i), local axes if fxl(i)
        integer(kind=8) :: nfx = 0
        character(len=8) :: fxn(6, 8) = ' '
        real(kind=8) :: fxc(8) = 0.d0
        aster_logical :: fxl(8) = ASTER_FALSE
    end type pco_load
!
contains
!
! Geometry and axes. xyz(3, 3): coordinates of nodes 1, 2, 3; orie: ALPHA,
! BETA, GAMMA of the element (only GAMMA is used, the chord gives ALPHA,
! BETA). ier = 1: degenerate cell (coincident nodes, middle node off the arc).
    subroutine pco_init(xyz, orie, el, ier)
        real(kind=8), intent(in) :: xyz(3, 3), orie(3)
        type(pco_elem), intent(inout) :: el
        integer(kind=8), intent(out) :: ier
        real(kind=8) :: a(3), b(3), axb(3), na, nb, nab, chord(3), lc, v(3), ang(3), pgl(3, 3)
        real(kind=8) :: sag, alpha, beta, phi3
        ier = 0
        el%x1 = xyz(:, 1)
        el%x2 = xyz(:, 2)
        el%x3 = xyz(:, 3)
        chord = el%x2-el%x1
        lc = norm2(chord)
        if (lc .le. 0.d0) then
            ier = 1
            return
        end if
        a = el%x1-el%x3
        b = el%x2-el%x3
        na = norm2(a)
        nb = norm2(b)
        if (na .le. 1.d-12*lc .or. nb .le. 1.d-12*lc) then
            ier = 1
            return
        end if
        axb = cross(a, b)
        nab = norm2(axb)
!       sagitta of the middle node over the chord
        sag = nab/lc
        el%curved = sag .gt. 1.d-10*lc
        if (el%curved) then
            el%cen = el%x3+cross(dot_product(a, a)*b-dot_product(b, b)*a, axb)/(2.d0*nab**2)
            el%rad = norm2(el%x1-el%cen)
            el%nrm = cross(el%x3-el%x1, el%x2-el%x3)
            el%nrm = el%nrm/norm2(el%nrm)
            el%e1 = (el%x1-el%cen)/el%rad
            el%e2 = cross(el%nrm, el%e1)
            v = (el%x2-el%cen)/el%rad
            el%theta = modulo(atan2(dot_product(v, el%e2), dot_product(v, el%e1)), 2.d0*pi)
            v = (el%x3-el%cen)/el%rad
            phi3 = modulo(atan2(dot_product(v, el%e2), dot_product(v, el%e1)), 2.d0*pi)
            if (phi3 .le. 0.d0 .or. phi3 .ge. el%theta) then
                ier = 1
                return
            end if
            el%leng = el%rad*el%theta
            el%s3 = el%rad*phi3
            el%nsub = max(1_8, ceiling(el%theta/(pi/16.d0), kind=8))
        else
            el%leng = lc
            el%s3 = dot_product(el%x3-el%x1, chord)/lc
            el%nsub = 1
        end if
        call angvx(chord, alpha, beta)
        ang = (/alpha, beta, orie(3)/)
        call matrot(ang, pgl)
        el%lamc = transpose(pgl)
    end subroutine pco_init
!
! Point and local axes (columns) at the arc abscissa s.
    subroutine pco_point(el, s, x, lam)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(in) :: s
        real(kind=8), intent(out) :: x(3), lam(3, 3)
        real(kind=8) :: phi
        if (el%curved) then
            phi = s/el%rad
            x = el%cen+el%rad*(cos(phi)*el%e1+sin(phi)*el%e2)
            lam = matmul(rotm(el%nrm, phi-0.5d0*el%theta), el%lamc)
        else
            x = el%x1+(s/el%leng)*(el%x2-el%x1)
            lam = el%lamc
        end if
    end subroutine pco_point
!
! Closest point of the arc (or of the segment) to p: arc abscissa s in
! [0, leng]; inside = false when that point of the circle (or of the line)
! lies off the element by more than tol times its opening (or length), or
! when p is on the axis of the circle (every point of the arc is then at the
! same distance).
    subroutine pco_project(el, p, tol, s, inside)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(in) :: p(3), tol
        real(kind=8), intent(out) :: s
        aster_logical, intent(out) :: inside
        real(kind=8) :: v(3), phi, xi
        inside = ASTER_TRUE
        s = 0.d0
        if (el%curved) then
            v = p-el%cen
            v = v-dot_product(v, el%nrm)*el%nrm
            if (norm2(v) .le. 1.d-12*el%rad) then
                inside = ASTER_FALSE
                return
            end if
            phi = modulo(atan2(dot_product(v, el%e2), dot_product(v, el%e1)), 2.d0*pi)
            if (phi .gt. el%theta) then
                if (phi-el%theta .le. tol*el%theta) then
                    phi = el%theta
                else if (2.d0*pi-phi .le. tol*el%theta) then
                    phi = 0.d0
                else
                    inside = ASTER_FALSE
                    return
                end if
            end if
            s = el%rad*phi
        else
            xi = dot_product(p-el%x1, el%x2-el%x1)/el%leng**2
            if (xi .lt. -tol .or. xi .gt. 1.d0+tol) then
                inside = ASTER_FALSE
                return
            end if
            s = min(max(xi, 0.d0), 1.d0)*el%leng
        end if
    end subroutine pco_project
!
! Section properties at s: A, IY, IZ, AY, AZ, EY, EZ, JX.
! Variable section: the dimensions of a rectangle or a circle vary linearly
! and the properties are those of AFFE_CARA_ELEM (affgen) at s, the shear
! coefficients AY, AZ interpolated linearly; a general section follows the
! laws of a homothety: A with the square, IY, IZ, JX with the fourth power of
! a linear function, EY, EZ, AY, AZ linear.
    subroutine pco_section(el, s, sec)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(in) :: s
        real(kind=8), intent(out) :: sec(8)
        real(kind=8) :: t, gm(4), hy, hz, epy, epz, hyi, hzi, a, b, re, ri
        if (el%tvar .eq. 0) then
            sec = el%sec1
            return
        end if
        t = s/el%leng
        sec(4:7) = el%sec1(4:7)+t*(el%sec2(4:7)-el%sec1(4:7))
        if (el%tsec .eq. 1) then
            gm = el%geo1+t*(el%geo2-el%geo1)
            hy = gm(1)
            hz = gm(2)
            epy = gm(3)
            epz = gm(4)
            hyi = hy-2.d0*epy
            hzi = hz-2.d0*epz
            sec(1) = hy*hz-hyi*hzi
            sec(2) = (hy*hz**3-hyi*hzi**3)/12.d0
            sec(3) = (hz*hy**3-hzi*hyi**3)/12.d0
            sec(6:7) = 0.d0
            if (abs(hyi/hy) .le. 1.d-3 .or. abs(hzi/hz) .le. 1.d-3) then
                a = max(hy, hz)/2.d0
                b = min(hy, hz)/2.d0
                sec(8) = a*b**3*(16.d0/3.d0-3.36d0*b*(1.d0-b**4/(12.d0*a**4))/a)
            else
                sec(8) = 2.d0*epy*epz*(hy-epy)**2*(hz-epz)**2/(hy*epy+hz*epz-epy**2-epz**2)
            end if
        else if (el%tsec .eq. 2) then
            gm = el%geo1+t*(el%geo2-el%geo1)
            re = gm(1)
            ri = re-gm(2)
            sec(1) = pi*(re**2-ri**2)
            sec(2) = pi*(re**4-ri**4)/4.d0
            sec(3) = sec(2)
            sec(6:7) = 0.d0
            sec(8) = 2.d0*sec(2)
        else
            sec(1) = law(el%sec1(1), el%sec2(1), 2_8, t)
            sec(2) = law(el%sec1(2), el%sec2(2), 4_8, t)
            sec(3) = law(el%sec1(3), el%sec2(3), 4_8, t)
            sec(8) = law(el%sec1(8), el%sec2(8), 4_8, t)
        end if
    end subroutine pco_section
!
! Property of end values p1, p2 at the relative abscissa t, its n-th root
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
! Compliance of the section in local axes (6 x 6, components N, VY, VZ, MT,
! MFY, MFZ). The torque is taken about the shear centre, at (-EY, -EZ) from
! the centroid (EY, EZ of AFFE_CARA_ELEM: the centroid from the shear centre).
    subroutine pco_compl(el, s, cl)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(in) :: s
        real(kind=8), intent(out) :: cl(6, 6)
        real(kind=8) :: sec(8), c(6), ey, ez
        integer(kind=8) :: i
        call pco_section(el, s, sec)
        c(1) = 1.d0/(el%young*sec(1))
        c(2) = sec(4)/(el%shear*sec(1))
        c(3) = sec(5)/(el%shear*sec(1))
        c(4) = 1.d0/(el%shear*sec(8))
        c(5) = 1.d0/(el%young*sec(2))
        c(6) = 1.d0/(el%young*sec(3))
!       torque about the shear centre (ys, zs) = (-EY, -EZ):
!       MTs = MT + zs VY - ys VZ = MT - EZ VY + EY VZ
        ey = sec(6)
        ez = sec(7)
        cl = 0.d0
        do i = 1, 6
            cl(i, i) = c(i)
        end do
        cl(2, 2) = cl(2, 2)+ez*ez*c(4)
        cl(3, 3) = cl(3, 3)+ey*ey*c(4)
        cl(2, 3) = -ez*ey*c(4)
        cl(3, 2) = cl(2, 3)
        cl(2, 4) = -ez*c(4)
        cl(4, 2) = cl(2, 4)
        cl(3, 4) = ey*c(4)
        cl(4, 3) = cl(3, 4)
    end subroutine pco_compl
!
! Compliance in global axes at s, with the point and the axes.
    subroutine pco_cglob(el, s, x, lam, cg)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(in) :: s
        real(kind=8), intent(out) :: x(3), lam(3, 3), cg(6, 6)
        real(kind=8) :: cl(6, 6), l6(6, 6)
        call pco_point(el, s, x, lam)
        call pco_compl(el, s, cl)
        l6 = 0.d0
        l6(1:3, 1:3) = lam
        l6(4:6, 4:6) = lam
        cg = matmul(l6, matmul(cl, transpose(l6)))
    end subroutine pco_cglob
!
! Composite Gauss-Legendre rule on [a, b]: n points sp, weights wp.
    subroutine pco_quad(el, a, b, n, sp, wp)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(in) :: a, b
        integer(kind=8), intent(out) :: n
        real(kind=8), intent(out) :: sp(:), wp(:)
        real(kind=8) :: xg(ngl), wg(ngl), h
        integer(kind=8) :: m, k, i
        call gauss16(xg, wg)
        m = max(1_8, ceiling(dble(el%nsub)*(b-a)/el%leng-1.d-12, kind=8))
        if (el%tvar .ne. 0) m = max(m, 8_8)
        h = (b-a)/dble(m)
        n = 0
        do k = 1, m
            do i = 1, ngl
                n = n+1
                sp(n) = a+h*(dble(k-1)+0.5d0*(1.d0+xg(i)))
                wp(n) = 0.5d0*h*wg(i)
            end do
        end do
    end subroutine pco_quad
!
! Transport of a force at xb to a force and moment about xa (6 x 6).
    function jtr(xa, xb) result(j)
        real(kind=8), intent(in) :: xa(3), xb(3)
        real(kind=8) :: j(6, 6)
        integer(kind=8) :: i
        j = 0.d0
        do i = 1, 6
            j(i, i) = 1.d0
        end do
        j(4:6, 1:3) = skew(xb-xa)
    end function jtr
!
! Flexibility of node 2, node 1 clamped (6 x 6, global axes).
    subroutine pco_flex(el, f)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(out) :: f(6, 6)
        real(kind=8) :: sp(512), wp(512), x(3), lam(3, 3), cg(6, 6), j(6, 6)
        integer(kind=8) :: n, i
        call pco_quad(el, 0.d0, el%leng, n, sp, wp)
        f = 0.d0
        do i = 1, n
            call pco_cglob(el, sp(i), x, lam, cg)
            j = jtr(x, el%x2)
            f = f+wp(i)*matmul(transpose(j), matmul(cg, j))
        end do
    end subroutine pco_flex
!
! Stiffness: K22 = F^-1 (6 x 6), G (12 x 6) and K = G K22 G^T (12 x 12).
! ier = 1 if the flexibility is singular.
    subroutine pco_rigi(el, k22, g, kel, ier)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(out) :: k22(6, 6), g(12, 6), kel(12, 12)
        integer(kind=8), intent(out) :: ier
        real(kind=8) :: f(6, 6), tt(6, 6)
        integer(kind=8) :: i
        call pco_flex(el, f)
        call inv6(f, k22, ier)
        if (ier .ne. 0) return
!       T^T = [[I, 0], [skew(x2 - x1), I]]
        tt = jtr(el%x1, el%x2)
        g = 0.d0
        g(1:6, 1:6) = -tt
        do i = 1, 6
            g(6+i, i) = 1.d0
        end do
        kel = matmul(g, matmul(k22, transpose(g)))
!       exact symmetry
        kel = 0.5d0*(kel+transpose(kel))
    end subroutine pco_rigi
!
! Distributed load (force, moment per unit arc length, global axes) at s.
    subroutine pco_qat(el, ld, s, q)
        type(pco_elem), intent(in) :: el
        type(pco_load), intent(in) :: ld
        real(kind=8), intent(in) :: s
        real(kind=8), intent(out) :: q(6)
        real(kind=8) :: x(3), lam(3, 3), sec(8), valpar(13), qq(6), nm(6, 12), w(6), dr(3, 3)
        real(kind=8) :: qg(6), qv
        character(len=8), parameter :: nompar(13) = (/'X       ', 'Y       ', 'Z       ', &
                                                      'DX      ', 'DY      ', 'DZ      ', &
                                                      'VITE_X  ', 'VITE_Y  ', 'VITE_Z  ', &
                                                      'ACCE_X  ', 'ACCE_Y  ', 'ACCE_Z  ', &
                                                      'INST    '/)
        integer(kind=8) :: i, ier, nbpar, k
        real(kind=8) :: xi
        q = 0.d0
        call pco_point(el, s, x, lam)
!       distributed loads of the tables: local (qq) or global (qg) axes
        qq = 0.d0
        qg = 0.d0
        do i = 1, ld%nsg
            if (s .lt. ld%sga(i) .or. s .gt. ld%sgb(i) .or. ld%sgb(i) .le. ld%sga(i)) cycle
            xi = (s-ld%sga(i))/(ld%sgb(i)-ld%sga(i))
            k = ld%sgc(i)
            qv = ld%sgv(1, i)*(1.d0-xi)*(1.d0-2.d0*xi)+4.d0*ld%sgv(2, i)*xi*(1.d0-xi)+ &
                 ld%sgv(3, i)*xi*(2.d0*xi-1.d0)
            if (ld%sgr(i) .eq. 1) then
                qq(k) = qq(k)+qv
            else
                if (ld%sgr(i) .eq. 3) qv = qv*sqrt(max(0.d0, 1.d0-lam(mod(k-1, 3)+1, 1)**2))
                qg(k) = qg(k)+qv
            end if
        end do
        q(1:3) = matmul(lam, qq(1:3))+qg(1:3)
        q(4:6) = matmul(lam, qq(4:6))+qg(4:6)
        if (ld%lgrav .or. ld%ldyn) call pco_section(el, s, sec)
        if (ld%lgrav) q(1:3) = q(1:3)+el%rho*sec(1)*ld%grav
        if (ld%lreal) then
            qq = ld%q
            if (ld%lrloc) then
                q(1:3) = q(1:3)+matmul(lam, qq(1:3))
                q(4:6) = q(4:6)+matmul(lam, qq(4:6))
            else
                q = q+qq
            end if
        end if
        if (ld%lfunc) then
            valpar = 0.d0
            valpar(1:3) = x
            valpar(4:6) = el%x2-el%x1
            nbpar = 12
            if (ld%linst) then
                nbpar = 13
                valpar(13) = ld%inst
            end if
            do i = 1, 6
                call fointe('FM', ld%fname(i), nbpar, nompar, valpar, qq(i), ier)
            end do
            if (ld%lfloc) then
                q(1:3) = q(1:3)+matmul(lam, qq(1:3))
                q(4:6) = q(4:6)+matmul(lam, qq(4:6))
            else
                q = q+qq
            end if
        end if
        do k = 1, ld%nfx
            valpar = 0.d0
            valpar(1:3) = x
            valpar(4:6) = el%x2-el%x1
            valpar(13) = ld%inst
            do i = 1, 6
                call fointe('FM', ld%fxn(i, k), 13_8, nompar, valpar, qq(i), ier)
            end do
            qq = ld%fxc(k)*qq
            if (ld%fxl(k)) then
                q(1:3) = q(1:3)+matmul(lam, qq(1:3))
                q(4:6) = q(4:6)+matmul(lam, qq(4:6))
            else
                q = q+qq
            end if
        end do
        if (ld%ldyn) then
            call pco_shape(el, ld%k22, ld%g, s, nm)
            w = matmul(nm, ld%acc)
            dr = 0.d0
            dr(1, 1) = el%rho*(sec(2)+sec(3))
            dr(2, 2) = el%rho*sec(2)
            dr(3, 3) = el%rho*sec(3)
            dr = matmul(lam, matmul(dr, transpose(lam)))
            q(1:3) = q(1:3)-el%rho*sec(1)*w(1:3)
            q(4:6) = q(4:6)-matmul(dr, w(4:6))
        end if
    end subroutine pco_qat
!
! Particular internal forces S0(s) of the loads (global axes, moment about x(s)).
    subroutine pco_s0(el, ld, s, s0)
        type(pco_elem), intent(in) :: el
        type(pco_load), intent(in) :: ld
        real(kind=8), intent(in) :: s
        real(kind=8), intent(out) :: s0(6)
        real(kind=8) :: sp(512), wp(512), x(3), xt(3), lam(3, 3), q(6)
        integer(kind=8) :: n, i
        real(kind=8) :: br(256), f(6)
        integer(kind=8) :: nb, ib
        s0 = 0.d0
        if (.not. pco_loaded(ld) .or. s .ge. el%leng) return
        call pco_point(el, s, x, lam)
        call breaks(el, ld, s, el%leng, nb, br)
        do ib = 1, nb-1
            call pco_quad(el, br(ib), br(ib+1), n, sp, wp)
            do i = 1, n
                call pco_qat(el, ld, sp(i), q)
                call pco_point(el, sp(i), xt, lam)
                s0(1:3) = s0(1:3)+wp(i)*q(1:3)
                s0(4:6) = s0(4:6)+wp(i)*(cross(xt-x, q(1:3))+q(4:6))
            end do
        end do
!       point loads beyond s
        do i = 1, ld%npt
            if (ld%pts(i) .le. s) cycle
            call pco_point(el, ld%pts(i), xt, lam)
            f = ld%ptv(:, i)
            if (ld%ptr(i) .eq. 1) then
                f(1:3) = matmul(lam, ld%ptv(1:3, i))
                f(4:6) = matmul(lam, ld%ptv(4:6, i))
            end if
            s0(1:3) = s0(1:3)+f(1:3)
            s0(4:6) = s0(4:6)+cross(xt-x, f(1:3))+f(4:6)
        end do
    end subroutine pco_s0
!
! Displacement of node 2 (node 1 clamped) due to the loads: dq = int J^T C S0.
    subroutine pco_dq(el, ld, dq)
        type(pco_elem), intent(in) :: el
        type(pco_load), intent(in) :: ld
        real(kind=8), intent(out) :: dq(6)
        real(kind=8) :: sp(512), wp(512), x(3), lam(3, 3), cg(6, 6), s0(6), j(6, 6)
        integer(kind=8) :: n, i
        real(kind=8) :: br(256)
        integer(kind=8) :: nb, ib
        dq = 0.d0
        if (.not. pco_loaded(ld)) return
        call breaks(el, ld, 0.d0, el%leng, nb, br)
        do ib = 1, nb-1
            call pco_quad(el, br(ib), br(ib+1), n, sp, wp)
            do i = 1, n
                call pco_cglob(el, sp(i), x, lam, cg)
                call pco_s0(el, ld, sp(i), s0)
                j = jtr(x, el%x2)
                dq = dq+wp(i)*matmul(transpose(j), matmul(cg, s0))
            end do
        end do
    end subroutine pco_dq
!
! Displacement of node 2 (node 1 clamped) due to uniform initial strains e0
! (local generalised strains EPX, GAY, GAZ, GAT, KY, KZ).
    subroutine pco_initstrain(el, e0, de, fnam, inst)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(in) :: e0(6)
        real(kind=8), intent(out) :: de(6)
        character(len=8), intent(in), optional :: fnam(3)
        real(kind=8), intent(in), optional :: inst
        real(kind=8) :: sp(512), wp(512), x(3), lam(3, 3), eg(6), j(6, 6), e(6), valpar(4)
        character(len=8), parameter :: nompar(4) = (/'X       ', 'Y       ', 'Z       ', &
                                                     'INST    '/)
        integer(kind=8) :: n, i, ier
        de = 0.d0
        if (all(e0 .eq. 0.d0) .and. .not. present(fnam)) return
        call pco_quad(el, 0.d0, el%leng, n, sp, wp)
        e = e0
        do i = 1, n
            call pco_point(el, sp(i), x, lam)
!           strains given by functions (EPX, KY, KZ) at the point of the arc
            if (present(fnam)) then
                valpar(1:3) = x
                valpar(4) = inst
                call fointe('FM', fnam(1), 4, nompar, valpar, e(1), ier)
                call fointe('FM', fnam(2), 4, nompar, valpar, e(5), ier)
                call fointe('FM', fnam(3), 4, nompar, valpar, e(6), ier)
            end if
            eg(1:3) = matmul(lam, e(1:3))
            eg(4:6) = matmul(lam, e(4:6))
            j = jtr(x, el%x2)
            de = de+wp(i)*matmul(transpose(j), eg)
        end do
    end subroutine pco_initstrain
!
! Equivalent nodal loads (12, global axes) of the distributed loads ld and of
! the initial strains e0: f = G K22 (dq + de) + [S0(0) ; 0].
    subroutine pco_loadvec(el, k22, g, ld, e0, f, fnam, inst)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(in) :: k22(6, 6), g(12, 6), e0(6)
        type(pco_load), intent(in) :: ld
        real(kind=8), intent(out) :: f(12)
        character(len=8), intent(in), optional :: fnam(3)
        real(kind=8), intent(in), optional :: inst
        real(kind=8) :: dq(6), de(6), s0(6), x(3), lam(3, 3), fp(6)
        integer(kind=8) :: i
        call pco_dq(el, ld, dq)
        if (present(fnam)) then
            call pco_initstrain(el, e0, de, fnam, inst)
        else
            call pco_initstrain(el, e0, de)
        end if
        f = matmul(g, matmul(k22, dq+de))
        call pco_s0(el, ld, 0.d0, s0)
        f(1:6) = f(1:6)+s0
! point loads at node 1 (pco_s0 counts those beyond s only)
        do i = 1, ld%npt
            if (ld%pts(i) .gt. 0.d0) cycle
            call pco_point(el, 0.d0, x, lam)
            fp = ld%ptv(:, i)
            if (ld%ptr(i) .eq. 1) then
                fp(1:3) = matmul(lam, ld%ptv(1:3, i))
                fp(4:6) = matmul(lam, ld%ptv(4:6, i))
            end if
            f(1:6) = f(1:6)+fp
        end do
    end subroutine pco_loadvec
!
! Exact internal forces in local axes (N, VY, VZ, MT, MFY, MFZ) at the arc
! abscissae sv(1:nv): S = J(s) p2 + S0(s), p2 the force and moment applied to
! the element at node 2 (rows 7:12 of K d - f, f the equivalent nodal loads of
! the loads ld and of the initial strains), S0 that of the loads ld.
    subroutine pco_state(el, ld, p2, nv, sv, sl)
        type(pco_elem), intent(in) :: el
        type(pco_load), intent(in) :: ld
        real(kind=8), intent(in) :: p2(6), sv(*)
        integer(kind=8), intent(in) :: nv
        real(kind=8), intent(out) :: sl(6, *)
        real(kind=8) :: s0(6), x(3), lam(3, 3), sg(6)
        integer(kind=8) :: i
        do i = 1, nv
            call pco_point(el, sv(i), x, lam)
            call pco_s0(el, ld, sv(i), s0)
            sg = matmul(jtr(x, el%x2), p2)+s0
            sl(1:3, i) = matmul(transpose(lam), sg(1:3))
            sl(4:6, i) = matmul(transpose(lam), sg(4:6))
        end do
    end subroutine pco_state
!
! True if some distributed load is defined.
    function pco_loaded(ld) result(l)
        type(pco_load), intent(in) :: ld
        aster_logical :: l
        l = ld%lgrav .or. ld%lreal .or. ld%lfunc .or. ld%ldyn .or. ld%npt .gt. 0 .or. &
            ld%nsg .gt. 0 .or. ld%nfx .gt. 0
    end function pco_loaded
!
! Static shape functions at s: displacement and rotation (global) of the
! unloaded element, w(s) = N(s) d, N (6 x 12).
    subroutine pco_shape(el, k22, g, s, nm)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(in) :: k22(6, 6), g(12, 6), s
        real(kind=8), intent(out) :: nm(6, 12)
        real(kind=8) :: sp(512), wp(512), xs(3), x(3), lam(3, 3), cg(6, 6), fs(6, 6)
        integer(kind=8) :: n, i
        call pco_point(el, s, xs, lam)
        fs = 0.d0
        if (s .gt. 0.d0) then
            call pco_quad(el, 0.d0, s, n, sp, wp)
            do i = 1, n
                call pco_cglob(el, sp(i), x, lam, cg)
                fs = fs+wp(i)*matmul(transpose(jtr(x, xs)), matmul(cg, jtr(x, el%x2)))
            end do
        end if
        nm = matmul(fs, matmul(k22, transpose(g)))
!       rigid motion of node 1: u = u1 + theta1 x (x(s) - x1)
        do i = 1, 6
            nm(i, i) = nm(i, i)+1.d0
        end do
        nm(1:3, 4:6) = nm(1:3, 4:6)-skew(xs-el%x1)
    end subroutine pco_shape
!
! Displacements and rotations (global) at s of the unloaded element.
    subroutine pco_disp(el, k22, g, d, s, w)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(in) :: k22(6, 6), g(12, 6), d(12), s
        real(kind=8), intent(out) :: w(6)
        real(kind=8) :: nm(6, 12)
        call pco_shape(el, k22, g, s, nm)
        w = matmul(nm, d)
    end subroutine pco_disp
!
! Consistent mass matrix (12 x 12, global axes), total mass and the integrals
! for MASS_INER: xm(3) = int rho A x ds, xi(3, 3) = int rho A x x^T ds and
! ri(3, 3) = int rho Lam diag(Iy + Iz, Iy, Iz) Lam^T ds.
    subroutine pco_mass(el, k22, g, mel, mtot, xm, xi, ri)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(in) :: k22(6, 6), g(12, 6)
        real(kind=8), intent(out) :: mel(12, 12), mtot, xm(3), xi(3, 3), ri(3, 3)
        real(kind=8) :: sp(512), wp(512), x(3), lam(3, 3), sec(8), nm(6, 12), mr(6, 6)
        real(kind=8) :: dr(3, 3)
        integer(kind=8) :: n, i
        mel = 0.d0
        mtot = 0.d0
        xm = 0.d0
        xi = 0.d0
        ri = 0.d0
        call pco_quad(el, 0.d0, el%leng, n, sp, wp)
        do i = 1, n
            call pco_point(el, sp(i), x, lam)
            call pco_section(el, sp(i), sec)
            call pco_shape(el, k22, g, sp(i), nm)
            dr = 0.d0
            dr(1, 1) = el%rho*(sec(2)+sec(3))
            dr(2, 2) = el%rho*sec(2)
            dr(3, 3) = el%rho*sec(3)
            dr = matmul(lam, matmul(dr, transpose(lam)))
            mr = 0.d0
            mr(1, 1) = el%rho*sec(1)
            mr(2, 2) = el%rho*sec(1)
            mr(3, 3) = el%rho*sec(1)
            mr(4:6, 4:6) = dr
            mel = mel+wp(i)*matmul(transpose(nm), matmul(mr, nm))
            mtot = mtot+wp(i)*el%rho*sec(1)
            xm = xm+wp(i)*el%rho*sec(1)*x
            xi = xi+wp(i)*el%rho*sec(1)*spread(x, 2, 3)*spread(x, 1, 3)
            ri = ri+wp(i)*dr
        end do
        mel = 0.5d0*(mel+transpose(mel))
    end subroutine pco_mass
!
! ----------------------------------------------------------------------------
!
! Ends of the pieces of [a, b] between the abscissae where a load of the
! tables starts, ends or is applied: br(1) = a < ... < br(nb) = b.
    subroutine breaks(el, ld, a, b, nb, br)
        type(pco_elem), intent(in) :: el
        type(pco_load), intent(in) :: ld
        real(kind=8), intent(in) :: a, b
        integer(kind=8), intent(out) :: nb
        real(kind=8), intent(out) :: br(:)
        real(kind=8) :: t, tol
        integer(kind=8) :: i, k
        tol = 1.d-12*el%leng
        nb = 2
        br(1) = a
        br(2) = b
        do i = 1, ld%npt
            call insert(ld%pts(i))
        end do
        do i = 1, ld%nsg
            call insert(ld%sga(i))
            call insert(ld%sgb(i))
        end do
    contains
        subroutine insert(x)
            real(kind=8), intent(in) :: x
            if (x .le. a+tol .or. x .ge. b-tol) return
            do k = 1, nb
                if (abs(br(k)-x) .le. tol) return
            end do
            if (nb .ge. size(br)) call utmess('F', 'POUTRECOURBE_9')
            nb = nb+1
            br(nb) = x
            do k = nb, 2, -1
                if (br(k-1) .le. br(k)) exit
                t = br(k)
                br(k) = br(k-1)
                br(k-1) = t
            end do
        end subroutine insert
    end subroutine breaks
!
! Point force and moment v at the arc abscissa s, in the local axes of the arc
! at the point (rep = 1, default) or in the global axes (rep = 2 or 3).
    subroutine pco_add_point(ld, s, v, rep)
        type(pco_load), intent(inout) :: ld
        real(kind=8), intent(in) :: s, v(6)
        integer(kind=8), intent(in), optional :: rep
        real(kind=8), allocatable :: ts(:), tv(:, :)
        integer(kind=8), allocatable :: tr(:)
        if (.not. allocated(ld%pts)) allocate (ld%pts(8), ld%ptv(6, 8), ld%ptr(8))
        if (ld%npt .ge. size(ld%pts)) then
            allocate (ts(2*size(ld%pts)), tv(6, 2*size(ld%pts)), tr(2*size(ld%pts)))
            ts(1:ld%npt) = ld%pts(1:ld%npt)
            tv(:, 1:ld%npt) = ld%ptv(:, 1:ld%npt)
            tr(1:ld%npt) = ld%ptr(1:ld%npt)
            call move_alloc(ts, ld%pts)
            call move_alloc(tv, ld%ptv)
            call move_alloc(tr, ld%ptr)
        end if
        ld%npt = ld%npt+1
        ld%pts(ld%npt) = s
        ld%ptv(:, ld%npt) = v
        ld%ptr(ld%npt) = 1
        if (present(rep)) ld%ptr(ld%npt) = min(rep, 2_8)
    end subroutine pco_add_point
!
! Distributed load of the component c (1 to 6) on [a, b], quadratic through
! the values v(1:3) at a, (a + b) / 2 and b; axes rep (1 local, default; 2
! global; 3 global per unit projected length).
    subroutine pco_add_seg(ld, c, a, b, v, rep)
        type(pco_load), intent(inout) :: ld
        integer(kind=8), intent(in) :: c
        real(kind=8), intent(in) :: a, b, v(3)
        integer(kind=8), intent(in), optional :: rep
        real(kind=8), allocatable :: ta(:), tb(:), tv(:, :)
        integer(kind=8), allocatable :: tc(:), tr(:)
        integer(kind=8) :: n
        if (.not. allocated(ld%sga)) allocate (ld%sga(8), ld%sgb(8), ld%sgv(3, 8), ld%sgc(8), &
                                               ld%sgr(8))
        if (ld%nsg .ge. size(ld%sga)) then
            n = 2*size(ld%sga)
            allocate (ta(n), tb(n), tv(3, n), tc(n), tr(n))
            ta(1:ld%nsg) = ld%sga(1:ld%nsg)
            tb(1:ld%nsg) = ld%sgb(1:ld%nsg)
            tv(:, 1:ld%nsg) = ld%sgv(:, 1:ld%nsg)
            tc(1:ld%nsg) = ld%sgc(1:ld%nsg)
            tr(1:ld%nsg) = ld%sgr(1:ld%nsg)
            call move_alloc(ta, ld%sga)
            call move_alloc(tb, ld%sgb)
            call move_alloc(tv, ld%sgv)
            call move_alloc(tc, ld%sgc)
            call move_alloc(tr, ld%sgr)
        end if
        ld%nsg = ld%nsg+1
        ld%sga(ld%nsg) = a
        ld%sgb(ld%nsg) = b
        ld%sgv(:, ld%nsg) = v
        ld%sgc(ld%nsg) = c
        ld%sgr(ld%nsg) = 1
        if (present(rep)) ld%sgr(ld%nsg) = rep
    end subroutine pco_add_seg
!
! State of the loaded element at the arc abscissa s, from the displacements d
! (12, global) of its end nodes: internal forces sl (local axes N, VY, VZ, MT,
! MFY, MFZ; loads at s itself excluded, they act beyond the section) and the
! displacement and rotation w (global). Imposed strains: e0 (uniform, local)
! plus fcoef times the functions fnam of X, Y, Z, INST for EPX, KY, KZ. With
! node 2 force p2 = K22 (G^T d - dq - de), the section force is
! S(x) = J(x) p2 + S0(x) and, by the virtual work of unit loads at s,
!   w(s) = [u1 + theta1 x (X(s) - X1) ; theta1] + int_0^s J(x, X(s))^T (C S + e) dx.
! gap: closure error |w(leng) - d2| (translations plus leng times rotations).
    subroutine pco_station(el, k22, g, ld, e0, d, ns, sv, sl, w, gap, fnam, inst, fcoef)
        type(pco_elem), intent(in) :: el
        real(kind=8), intent(in) :: k22(6, 6), g(12, 6), e0(6), d(12), sv(*)
        type(pco_load), intent(in) :: ld
        integer(kind=8), intent(in) :: ns
        real(kind=8), intent(out) :: sl(6, *), w(6, *), gap
        character(len=8), intent(in), optional :: fnam(3)
        real(kind=8), intent(in), optional :: inst, fcoef
        real(kind=8) :: dq(6), de(6), df(6), p2(6), xs(3), lam(3, 3), x(3), cg(6, 6), s0(6)
        real(kind=8) :: sg(6), eg(6), e(6), sp(512), wp(512), br(256), wl(6), valpar(4), fv(3)
        real(kind=8), parameter :: zero6(6) = 0.d0
        character(len=8), parameter :: nompar(4) = (/'X       ', 'Y       ', 'Z       ', &
                                                     'INST    '/)
        integer(kind=8) :: n, i, k, nb, ib, ier
        aster_logical :: lfn
        lfn = present(fnam)
        call pco_dq(el, ld, dq)
        call pco_initstrain(el, e0, de)
        if (lfn) then
            call pco_initstrain(el, zero6, df, fnam, inst)
            de = de+fcoef*df
        end if
        p2 = matmul(k22, matmul(transpose(g), d)-dq-de)
        call pco_state(el, ld, p2, ns, sv, sl)
        gap = 0.d0
        do k = 1, ns+1
            if (k .le. ns) then
                call pco_point(el, sv(k), xs, lam)
                call breaks(el, ld, 0.d0, sv(k), nb, br)
            else
                call pco_point(el, el%leng, xs, lam)
                call breaks(el, ld, 0.d0, el%leng, nb, br)
            end if
            wl(1:3) = d(1:3)+cross(d(4:6), xs-el%x1)
            wl(4:6) = d(4:6)
            do ib = 1, nb-1
                if (br(ib+1) .le. br(ib)) cycle
                call pco_quad(el, br(ib), br(ib+1), n, sp, wp)
                do i = 1, n
                    call pco_cglob(el, sp(i), x, lam, cg)
                    call pco_s0(el, ld, sp(i), s0)
                    sg = matmul(jtr(x, el%x2), p2)+s0
                    e = e0
                    if (lfn) then
                        valpar(1:3) = x
                        valpar(4) = inst
                        call fointe('FM', fnam(1), 4, nompar, valpar, fv(1), ier)
                        call fointe('FM', fnam(2), 4, nompar, valpar, fv(2), ier)
                        call fointe('FM', fnam(3), 4, nompar, valpar, fv(3), ier)
                        e(1) = e(1)+fcoef*fv(1)
                        e(5) = e(5)+fcoef*fv(2)
                        e(6) = e(6)+fcoef*fv(3)
                    end if
                    eg(1:3) = matmul(lam, e(1:3))
                    eg(4:6) = matmul(lam, e(4:6))
                    wl = wl+wp(i)*matmul(transpose(jtr(x, xs)), matmul(cg, sg)+eg)
                end do
            end do
            if (k .le. ns) then
                w(:, k) = wl
            else
                gap = maxval(abs(wl(1:3)-d(7:9)))+el%leng*maxval(abs(wl(4:6)-d(10:12)))
            end if
        end do
    end subroutine pco_station
!
! Further FORCE_POUTRE by functions: names (FX..MZ), multiplier, local axes.
    subroutine pco_add_func(ld, names, coef, lloc)
        type(pco_load), intent(inout) :: ld
        character(len=8), intent(in) :: names(6)
        real(kind=8), intent(in) :: coef
        aster_logical, intent(in) :: lloc
        if (ld%nfx .ge. size(ld%fxc)) call utmess('F', 'POUTRECOURBE_10')
        ld%nfx = ld%nfx+1
        ld%fxn(:, ld%nfx) = names
        ld%fxc(ld%nfx) = coef
        ld%fxl(ld%nfx) = lloc
    end subroutine pco_add_func
!
    function cross(a, b) result(c)
        real(kind=8), intent(in) :: a(3), b(3)
        real(kind=8) :: c(3)
        c(1) = a(2)*b(3)-a(3)*b(2)
        c(2) = a(3)*b(1)-a(1)*b(3)
        c(3) = a(1)*b(2)-a(2)*b(1)
    end function cross
!
    function skew(r) result(m)
        real(kind=8), intent(in) :: r(3)
        real(kind=8) :: m(3, 3)
        m = 0.d0
        m(1, 2) = -r(3)
        m(1, 3) = r(2)
        m(2, 1) = r(3)
        m(2, 3) = -r(1)
        m(3, 1) = -r(2)
        m(3, 2) = r(1)
    end function skew
!
! Rotation of angle a about the unit vector n (Rodrigues).
    function rotm(n, a) result(r)
        real(kind=8), intent(in) :: n(3), a
        real(kind=8) :: r(3, 3), k(3, 3)
        integer(kind=8) :: i
        k = skew(n)
        r = sin(a)*k+(1.d0-cos(a))*matmul(k, k)
        do i = 1, 3
            r(i, i) = r(i, i)+1.d0
        end do
    end function rotm
!
! Inverse of a symmetric positive definite 6 x 6 matrix (Gauss-Jordan with
! partial pivoting). ier = 1 if singular.
    subroutine inv6(a, ai, ier)
        real(kind=8), intent(in) :: a(6, 6)
        real(kind=8), intent(out) :: ai(6, 6)
        integer(kind=8), intent(out) :: ier
        real(kind=8) :: w(6, 12), r(12), piv, amax
        integer(kind=8) :: i, j, k, p
        ier = 0
        w = 0.d0
        w(:, 1:6) = a
        do i = 1, 6
            w(i, 6+i) = 1.d0
        end do
        amax = maxval(abs(a))
        do k = 1, 6
            p = k-1+maxloc(abs(w(k:6, k)), dim=1)
            if (abs(w(p, k)) .le. 1.d-14*amax) then
                ier = 1
                ai = 0.d0
                return
            end if
            if (p .ne. k) then
                r = w(k, :)
                w(k, :) = w(p, :)
                w(p, :) = r
            end if
            piv = w(k, k)
            w(k, :) = w(k, :)/piv
            do i = 1, 6
                if (i .ne. k) w(i, :) = w(i, :)-w(i, k)*w(k, :)
            end do
        end do
        ai = w(:, 7:12)
        do i = 1, 6
            do j = i+1, 6
                ai(i, j) = 0.5d0*(ai(i, j)+ai(j, i))
                ai(j, i) = ai(i, j)
            end do
        end do
    end subroutine inv6
!
! Gauss-Legendre rule of 16 points on [-1, 1].
    subroutine gauss16(x, w)
        real(kind=8), intent(out) :: x(ngl), w(ngl)
        real(kind=8), parameter :: xp(8) = (/0.0950125098376374401853193d0, &
                                             0.2816035507792589132304605d0, &
                                             0.4580167776572273863424194d0, &
                                             0.6178762444026437484466718d0, &
                                             0.7554044083550030338951012d0, &
                                             0.8656312023878317438804679d0, &
                                             0.9445750230732325760779884d0, &
                                             0.9894009349916499325961542d0/)
        real(kind=8), parameter :: wq(8) = (/0.1894506104550684962853967d0, &
                                             0.1826034150449235888667637d0, &
                                             0.1691565193950025381893121d0, &
                                             0.1495959888165767320815017d0, &
                                             0.1246289712555338720524763d0, &
                                             0.0951585116824927848099251d0, &
                                             0.0622535239386478928628438d0, &
                                             0.0271524594117540948517806d0/)
        integer(kind=8) :: i
        do i = 1, 8
            x(i) = -xp(9-i)
            w(i) = wq(9-i)
            x(8+i) = xp(i)
            w(8+i) = wq(i)
        end do
    end subroutine gauss16
!
end module poutre_courbe_module
