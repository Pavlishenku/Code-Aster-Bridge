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
module poutre_vlasov_module
!
! Exact non-uniform torsion (Vlasov) of a straight beam of constant section:
!
!     EIw theta'''' - GJ theta'' = m(x)
!
! with the twist theta (DRX) and the rate of twist theta' (GRX) as nodal
! degrees of freedom. The stiffness, the equivalent nodal loads of a linear
! distributed torque and the interior state are those of the exact solution,
! so that one element gives the exact nodal values whatever its length.
!
! mu = L sqrt(GJ/EIw). The dimensionless functions are evaluated with
! tanh(mu/2) for mu >= 1 and by their series in mu**2 (exact rational
! coefficients up to mu**16) below, where the closed forms lose digits.
! Order of the torsion degrees of freedom: (theta1, theta1', theta2, theta2').
!
! Generalised forces of the element (work conjugates):
!   Saint-Venant torque  Tsv = GJ theta'
!   bimoment             B   = EIw theta''   (sign of MECA_POU_D_TG, BX)
!   total torque         T   = GJ theta' - EIw theta'''
!
    implicit none
    private
!
#include "asterf_types.h"
!
    public :: vlasov_mu, vlasov_coef, vlasov_rigi, vlasov_forc, vlasov_hom, vlasov_ptka
    public :: vlasov_elas, vlasov_load_tw, vlasov_q4, vlasov_nl, vlasov_sief_forc
!
    real(kind=8), parameter :: mu_series = 1.d0
!
!   torsion-warping dofs of the element (theta1, theta1', theta2, theta2') and
!   start of the rows of the lower triangle of a 14 x 14 matrix stored by rows
    integer(kind=8), parameter :: idtw(4) = [4, 7, 11, 14]
    integer(kind=8), parameter :: iprow(14) = [0, 1, 3, 6, 10, 15, 21, 28, 36, 45, 55, &
                                               66, 78, 91]
!
!   series coefficients (powers mu**0, mu**2, ..., mu**16)
    real(kind=8), parameter :: s11(9) = [12.d0, 6.d0/5.d0, -1.d0/700.d0, 1.d0/63000.d0, &
                                         -37.d0/194040000.d0, 59.d0/25225200000.d0, &
                                         -2753.d0/95351256000000.d0, &
                                         827.d0/2315673360000000.d0, &
                                         -8386459.d0/1897184870380800000000.d0]
    real(kind=8), parameter :: s12(9) = [6.d0, 1.d0/10.d0, -1.d0/1400.d0, 1.d0/126000.d0, &
                                         -37.d0/388080000.d0, 59.d0/50450400000.d0, &
                                         -2753.d0/190702512000000.d0, &
                                         827.d0/4631346720000000.d0, &
                                         -8386459.d0/3794369740761600000000.d0]
    real(kind=8), parameter :: s22(9) = [4.d0, 2.d0/15.d0, -11.d0/6300.d0, 1.d0/27000.d0, &
                                         -509.d0/582120000.d0, 14617.d0/681080400000.d0, &
                                         -153221.d0/286053768000000.d0, &
                                         93589.d0/6947020080000000.d0, &
                                         -5806634689.d0/17074663833427200000000.d0]
    real(kind=8), parameter :: s24(9) = [2.d0, -1.d0/30.d0, 13.d0/12600.d0, -11.d0/378000.d0, &
                                         907.d0/1164240000.d0, -27641.d0/1362160800000.d0, &
                                         298183.d0/572107536000000.d0, &
                                         -184697.d0/13894040160000000.d0, &
                                         11537791247.d0/34149327666854400000000.d0]
    real(kind=8), parameter :: sp1(9) = [7.d0/20.d0, -1.d0/8400.d0, 1.d0/756000.d0, &
                                         -37.d0/2328480000.d0, 59.d0/302702400000.d0, &
                                         -2753.d0/1144215072000000.d0, &
                                         827.d0/27788080320000000.d0, &
                                         -8386459.d0/22766218444569600000000.d0, &
                                         28033727.d0/6146878980033792000000000.d0]
    real(kind=8), parameter :: sw1(9) = [1.d0/20.d0, -19.d0/25200.d0, 13.d0/756000.d0, &
                                         -109.d0/258720000.d0, 28703.d0/2724321600000.d0, &
                                         -303689.d0/1144215072000000.d0, &
                                         5647.d0/842063040000000.d0, &
                                         -891393077.d0/5253742717977600000000.d0, &
                                         26402759051.d0/6146878980033792000000000.d0]
    real(kind=8), parameter :: sw2(9) = [1.d0/30.d0, -1.d0/1575.d0, 1.d0/63000.d0, &
                                         -59.d0/145530000.d0, 7043.d0/681080400000.d0, &
                                         -12539.d0/47675628000000.d0, &
                                         46381.d0/6947020080000000.d0, &
                                         -361342207.d0/2134332979178400000000.d0, &
                                         732631259.d0/170746638334272000000000.d0]
!
contains
!
! --------------------------------------------------------------------------------------------------
!
    function vlasov_mu(gj, eiw, xl) result(mu)
!       mu = L sqrt(GJ/EIw), with GJ > 0 and EIw > 0 checked by the caller
        real(kind=8), intent(in) :: gj, eiw, xl
        real(kind=8) :: mu
        mu = xl*sqrt(gj/eiw)
    end function vlasov_mu
!
! --------------------------------------------------------------------------------------------------
!
    function poly(c, mu) result(v)
        real(kind=8), intent(in) :: c(9), mu
        real(kind=8) :: v, x2
        integer(kind=8) :: i
        x2 = mu*mu
        v = c(9)
        do i = 8, 1, -1
            v = v*x2+c(i)
        end do
    end function poly
!
! --------------------------------------------------------------------------------------------------
!
    subroutine vlasov_coef(mu, c)
!       c(1:4) = a11, a12, a22, a24 (stiffness), c(5:8) = p1, p2, w1, w2 (loads)
!         K = EIw [a11/L3, a12/L2; a22/L, a24/L] pattern, see vlasov_rigi
!         loads of m(x) = m1 (1-x/L) + m2 x/L, see vlasov_forc
        real(kind=8), intent(in) :: mu
        real(kind=8), intent(out) :: c(8)
        real(kind=8) :: t, d
!
        if (mu .lt. mu_series) then
            c(1) = poly(s11, mu)
            c(2) = poly(s12, mu)
            c(3) = poly(s22, mu)
            c(4) = poly(s24, mu)
            c(5) = poly(sp1, mu)
            c(6) = 0.5d0-c(5)
            c(7) = poly(sw1, mu)
            c(8) = poly(sw2, mu)
        else
            t = tanh(0.5d0*mu)
            d = mu-2.d0*t
            c(1) = mu**3/d
            c(2) = mu*mu*t/d
            c(3) = mu*(mu*(1.d0+t*t)-2.d0*t)/(2.d0*t*d)
            c(4) = mu*(2.d0*t-mu*(1.d0-t*t))/(2.d0*t*d)
            c(5) = (mu**3/3.d0-0.5d0*mu*mu*t-mu+2.d0*t)/(mu*mu*d)
            c(6) = 0.5d0-c(5)
            c(7) = (mu*mu*t+3.d0*mu*mu/t-18.d0*mu+24.d0*t)/(12.d0*mu*mu*d)
            c(8) = -(mu*t-3.d0*mu/t+6.d0)/(12.d0*mu*d)
        end if
    end subroutine vlasov_coef
!
! --------------------------------------------------------------------------------------------------
!
    subroutine vlasov_rigi(gj, eiw, xl, k4)
!       exact torsion-warping stiffness, order (theta1, theta1', theta2, theta2')
        real(kind=8), intent(in) :: gj, eiw, xl
        real(kind=8), intent(out) :: k4(4, 4)
        real(kind=8) :: c(8), s, r
!
        call vlasov_coef(vlasov_mu(gj, eiw, xl), c)
        s = eiw*c(1)/xl**3
        r = eiw*c(2)/xl**2
        k4(1, :) = [s, r, -s, r]
        k4(2, :) = [r, eiw*c(3)/xl, -r, eiw*c(4)/xl]
        k4(3, :) = [-s, -r, s, -r]
        k4(4, :) = [r, eiw*c(4)/xl, -r, eiw*c(3)/xl]
    end subroutine vlasov_rigi
!
! --------------------------------------------------------------------------------------------------
!
    subroutine vlasov_forc(gj, eiw, xl, m1, m2, f4)
!       exact equivalent nodal loads of the torque m(x) = m1 (1-x/L) + m2 x/L
!       per unit length: torques at the theta dofs, bimoments at the theta' dofs
        real(kind=8), intent(in) :: gj, eiw, xl, m1, m2
        real(kind=8), intent(out) :: f4(4)
        real(kind=8) :: c(8)
!
        call vlasov_coef(vlasov_mu(gj, eiw, xl), c)
        f4(1) = xl*(c(5)*m1+c(6)*m2)
        f4(2) = xl*xl*(c(7)*m1+c(8)*m2)
        f4(3) = xl*(c(6)*m1+c(5)*m2)
        f4(4) = -xl*xl*(c(8)*m1+c(7)*m2)
    end subroutine vlasov_forc
!
! --------------------------------------------------------------------------------------------------
!
    function rsh(a, b) result(v)
!       sinh(a)/sinh(b), b > 0, |a| <= b, without overflow
        real(kind=8), intent(in) :: a, b
        real(kind=8) :: v
        if (b .lt. 20.d0) then
            v = sinh(a)/sinh(b)
        else
            v = sign(1.d0, a)*exp(abs(a)-b)*(1.d0-exp(-2.d0*abs(a)))/(1.d0-exp(-2.d0*b))
        end if
    end function rsh
!
    function rch(a, b) result(v)
!       cosh(a)/sinh(b), b > 0, |a| <= b, without overflow
        real(kind=8), intent(in) :: a, b
        real(kind=8) :: v
        if (b .lt. 20.d0) then
            v = cosh(a)/sinh(b)
        else
            v = exp(abs(a)-b)*(1.d0+exp(-2.d0*abs(a)))/(1.d0-exp(-2.d0*b))
        end if
    end function rch
!
! --------------------------------------------------------------------------------------------------
!
    subroutine vlasov_hom(gj, eiw, xl, q4, x, d1, d2, d3)
!       theta', theta'', theta''' at the abscissa x (0 <= x <= L) of the
!       solution without span load taking the nodal values q4
!       (symmetric and antisymmetric parts about the middle of the element)
        real(kind=8), intent(in) :: gj, eiw, xl, q4(4), x
        real(kind=8), intent(out) :: d1, d2, d3
        real(kind=8) :: mu, c(8), sg, h, ds, da, ta, ra, rs1, rc1, e, y
!
        mu = vlasov_mu(gj, eiw, xl)
        call vlasov_coef(mu, c)
        sg = 2.d0*x/xl-1.d0
        h = 0.5d0*mu
        ds = 0.5d0*(q4(4)-q4(2))
        da = 0.5d0*(q4(2)+q4(4))
        ta = 0.5d0*(q4(3)-q4(1))
        ra = (da*xl-2.d0*ta)*c(2)
        if (mu .lt. 1.d-8) then
            rs1 = sg
            rc1 = 2.d0
            e = 0.25d0*sg*sg-1.d0/12.d0
            d3 = ra*rc1/xl**3
        else
!           rs1 = sinh(mu sg/2)/sinh(mu/2), rc1 = mu cosh(mu sg/2)/sinh(mu/2)
            rs1 = rsh(h*sg, h)
            rc1 = mu*rch(h*sg, h)
            if (mu .lt. mu_series) then
!               e = (rc1-2)/mu**2 without cancellation
!               y = sinh(h)-h by its series (h < 1/2)
                y = h*h/156.d0*(1.d0+h*h/210.d0*(1.d0+h*h/272.d0))
                y = h**3/6.d0*(1.d0+h*h/20.d0*(1.d0+h*h/42.d0*(1.d0+h*h/72.d0* &
                                                               (1.d0+h*h/110.d0*(1.d0+y)))))
                e = (2.d0*mu*sinh(0.5d0*h*sg)**2-2.d0*y)/(mu*mu*sinh(h))
            else
                e = (rc1-2.d0)/(mu*mu)
            end if
            d3 = ds*mu*mu*rs1/xl**2+ra*rc1/xl**3
        end if
        d1 = ds*rs1+2.d0*ta/xl+ra*e/xl
        d2 = ds*rc1/xl+ra*rs1/xl**2
    end subroutine vlasov_hom
!
! --------------------------------------------------------------------------------------------------
!
    subroutine vlasov_ptka(sk, e, a, xl, xiy, xiz, xjx, xig, g, alfay, alfaz, ey, ez)
!       stiffness of MECA_POU_D_TGV: that of MECA_POU_D_TG (ptka21) with the
!       exact torsion-warping block, before the shift to the shear centre
        real(kind=8), intent(out) :: sk(105)
        real(kind=8), intent(in) :: e, a, xl, xiy, xiz, xjx, xig, g, alfay, alfaz, ey, ez
#include "asterfort/pouex7.h"
#include "asterfort/ptka21.h"
#include "asterfort/utmess.h"
        real(kind=8) :: k4(4, 4), valr(2)
        integer(kind=8) :: i, j
!
        if (g*xjx .le. 0.d0 .or. e*xig .le. 0.d0) then
            valr = [xjx, xig]
            call utmess('F', 'VLASOV_1', nr=2, valr=valr)
        end if
        call ptka21(sk, e, a, xl, xiy, xiz, xjx, xig, g, alfay, alfaz, 0.d0, 0.d0)
        call vlasov_rigi(g*xjx, e*xig, xl, k4)
        do i = 1, 4
            do j = 1, i
                sk(iprow(idtw(i))+idtw(j)) = k4(i, j)
            end do
        end do
        call pouex7(sk, ey, ez)
    end subroutine vlasov_ptka
!
! --------------------------------------------------------------------------------------------------
!
    subroutine vlasov_elas(e, nu, poum)
!       E and NU of the element (mean temperature at the points of RIGI), at
!       the end of the step ('+', default) or at its start ('-')
        real(kind=8), intent(out) :: e, nu
        character(len=1), intent(in), optional :: poum
#include "jeveux.h"
#include "asterfort/jevech.h"
#include "asterfort/moytem.h"
#include "asterfort/rcvalb.h"
        integer(kind=8) :: imate, iret, icodre(2)
        real(kind=8) :: temp, valres(2)
        character(len=16), parameter :: nomres(2) = ['E ', 'NU']
        character(len=1) :: pm
!
        pm = '+'
        if (present(poum)) pm = poum
        call jevech('PMATERC', 'L', imate)
        call moytem('RIGI', 3, 1, pm, temp, iret)
        call rcvalb('RIGI', 1, 1, pm, zi(imate), ' ', 'ELAS', 1, 'TEMP', [temp], &
                    2, nomres, valres, icodre, 1)
        e = valres(1)
        nu = valres(2)
    end subroutine vlasov_elas
!
! --------------------------------------------------------------------------------------------------
!
    subroutine vlasov_load_tw(e, nu, xl, fer, qloc, ft4)
!       torsion-warping part of the equivalent nodal loads of MECA_POU_D_TGV, in
!       the local axes at the centroid: (torque 1, bimoment 1, torque 2, bimoment 2)
!         fer  : equivalent loads of ptfop1 (6 per node), whose bending part is kept
!         qloc : local distributed loads at the nodes (6 per node, from ptforp)
!       With ey, ez as read from CAGNPO (the values given to pouex7), the torque
!       about the shear centre C is m_C = m_G + ez q_y - ey q_z, whose exact loads
!       are moved back to the centroid like the stiffness (pouex7):
!       f_G(theta) = f_C(theta) + ey f(w) - ez f(v).
        real(kind=8), intent(in) :: e, nu, xl, fer(12), qloc(12)
        real(kind=8), intent(out) :: ft4(4)
#include "asterfort/poutre_modloc.h"
        integer(kind=8), parameter :: nb_cara = 4
        real(kind=8) :: vale_cara(nb_cara), g, m1, m2, f4(4), ey, ez
        character(len=8), parameter :: noms_cara(nb_cara) = ['EY1', 'EZ1', 'JX1', 'JG1']
!
        call poutre_modloc('CAGNPO', noms_cara, nb_cara, lvaleur=vale_cara)
        g = e/(2.d0*(1.d0+nu))
        ey = vale_cara(1)
        ez = vale_cara(2)
        m1 = qloc(4)+ez*qloc(2)-ey*qloc(3)
        m2 = qloc(10)+ez*qloc(8)-ey*qloc(9)
        call vlasov_forc(g*vale_cara(3), e*vale_cara(4), xl, m1, m2, f4)
        ft4(1) = f4(1)+ey*fer(3)-ez*fer(2)
        ft4(2) = f4(2)
        ft4(3) = f4(3)+ey*fer(9)-ez*fer(8)
        ft4(4) = f4(4)
    end subroutine vlasov_load_tw
! --------------------------------------------------------------------------------------------------
!
    subroutine vlasov_q4(gj, eiw, xl, s1, s2, q4)
!       nodal values (with theta1 = 0) of the solution without span load whose
!       theta' and theta'' at the points of FPG3 are s1 and s2. Of the three
!       modes of vlasov_hom, the symmetric and antisymmetric parts of theta'' at
!       the outer points give the warping ones (ds, ra) and theta' at the middle
!       point, where the symmetric mode vanishes, the relative twist ta.
        real(kind=8), intent(in) :: gj, eiw, xl, s1(3), s2(3)
        real(kind=8), intent(out) :: q4(4)
        real(kind=8) :: c(8), xg, a, vs(4), vr(4), vt(4), rs, rc, rr, e0, d1, d2, d3
        real(kind=8) :: ds, ra, ta
!
        call vlasov_coef(vlasov_mu(gj, eiw, xl), c)
!       unit modes: ds = 1; ra = 1; ta = 1 (the others zero)
        a = 1.d0/(xl*c(2))
        vs = [0.d0, -1.d0, 0.d0, 1.d0]
        vr = [0.d0, a, 0.d0, a]
        vt = [-1.d0, 2.d0/xl, 1.d0, 2.d0/xl]
        xg = 0.5d0*xl*(1.d0+sqrt(0.6d0))
        call vlasov_hom(gj, eiw, xl, vs, xg, d1, rc, d3)
        call vlasov_hom(gj, eiw, xl, vr, xg, d1, rr, d3)
        call vlasov_hom(gj, eiw, xl, vr, 0.5d0*xl, e0, d2, d3)
        ds = 0.5d0*(s2(1)+s2(3))/rc
        ra = 0.5d0*(s2(3)-s2(1))/rr
        ta = 0.5d0*xl*(s1(2)-ra*e0)
        q4 = ds*vs+ra*vr+ta*vt
    end subroutine vlasov_q4
!
! --------------------------------------------------------------------------------------------------
!
    subroutine vlasov_state(gj, eiw, xl, sief, q4)
!       nodal torsion-warping values of the state of a generalised stress field
!       at the points of FPG3 (7 components per point: Tsv 4th, B 7th)
        real(kind=8), intent(in) :: gj, eiw, xl, sief(21)
        real(kind=8), intent(out) :: q4(4)
        real(kind=8) :: s1(3), s2(3)
        integer(kind=8) :: kp
!
        do kp = 1, 3
            s1(kp) = sief(7*(kp-1)+4)/gj
            s2(kp) = sief(7*(kp-1)+7)/eiw
        end do
        call vlasov_q4(gj, eiw, xl, s1, s2, q4)
    end subroutine vlasov_state
!
! --------------------------------------------------------------------------------------------------
!
    subroutine vlasov_nl(xl, xjx, xjg, du, contm, contp, fl, klv, lvect, lsigm, lmatr)
!       MECA_POU_D_TGV in the nonlinear options (te0346, shear-centre axes,
!       after nmvmpo): the torsion-warping state at the start of the step is
!       recovered from the Saint-Venant torque and the bimoment of contm, at the
!       moduli of the start of the step as nmvmpo keeps the strains, incremented
!       by du and gives the exact nodal forces, generalised stresses and tangent
!       block in place of those of the interpolation of MECA_POU_D_TG.
        real(kind=8), intent(in) :: xl, xjx, xjg, du(14), contm(21)
        real(kind=8), intent(inout) :: contp(*), fl(14), klv(105)
        aster_logical, intent(in) :: lvect, lsigm, lmatr
#include "asterfort/utmess.h"
        real(kind=8) :: e, nu, em, num, gj, eiw, gjm, eiwm, q4(4), k4(4, 4), valr(2)
        real(kind=8) :: xg, d1, d2, d3
        integer(kind=8) :: i, j, kp
!
        call vlasov_elas(e, nu, '+')
        call vlasov_elas(em, num, '-')
        gj = e/(2.d0*(1.d0+nu))*xjx
        eiw = e*xjg
        gjm = em/(2.d0*(1.d0+num))*xjx
        eiwm = em*xjg
        if (gj .le. 0.d0 .or. eiw .le. 0.d0 .or. gjm .le. 0.d0 .or. eiwm .le. 0.d0) then
            valr = [xjx, xjg]
            call utmess('F', 'VLASOV_1', nr=2, valr=valr)
        end if
        call vlasov_rigi(gj, eiw, xl, k4)
        if (lmatr) then
            do i = 1, 4
                do j = 1, i
                    klv(iprow(idtw(i))+idtw(j)) = k4(i, j)
                end do
            end do
        end if
        if (lvect .or. lsigm) then
            call vlasov_state(gjm, eiwm, xl, contm, q4)
            do i = 1, 4
                q4(i) = q4(i)+du(idtw(i))
            end do
            if (lvect) then
                do i = 1, 4
                    fl(idtw(i)) = dot_product(k4(i, :), q4)
                end do
            end if
            if (lsigm) then
                do kp = 1, 3
                    xg = 0.5d0*xl*(1.d0+dble(kp-2)*sqrt(0.6d0))
                    call vlasov_hom(gj, eiw, xl, q4, xg, d1, d2, d3)
                    contp(7*(kp-1)+4) = gj*d1
                    contp(7*(kp-1)+7) = eiw*d2
                end do
            end if
        end if
    end subroutine vlasov_nl
!
! --------------------------------------------------------------------------------------------------
!
    subroutine vlasov_sief_forc(e, nu, xl, xjx, xjg, sief, f4)
!       exact torsion-warping nodal forces (shear-centre axes, order of the dofs
!       theta1, theta1', theta2, theta2') of the state of the generalised
!       stresses sief at the points of FPG3, as computed by vlasov_nl
        real(kind=8), intent(in) :: e, nu, xl, xjx, xjg, sief(21)
        real(kind=8), intent(out) :: f4(4)
        real(kind=8) :: gj, eiw, q4(4), k4(4, 4)
        integer(kind=8) :: i
!
        gj = e/(2.d0*(1.d0+nu))*xjx
        eiw = e*xjg
        call vlasov_rigi(gj, eiw, xl, k4)
        call vlasov_state(gj, eiw, xl, sief, q4)
        do i = 1, 4
            f4(i) = dot_product(k4(i, :), q4)
        end do
    end subroutine vlasov_sief_forc
!
end module poutre_vlasov_module
