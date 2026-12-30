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

subroutine te0058(option, nomte)
!
    use Behaviour_module, only: behaviourOption
    use cable_cate_module, only: cate_elem, cate_state, cate_init, cate_frame, cate_uniform, &
                                 cate_loaded, cate_shoot
!
    implicit none
!
#include "jeveux.h"
#include "asterfort/assert.h"
#include "asterfort/get_value_mode_local.h"
#include "asterfort/jevech.h"
#include "asterfort/rcvalb.h"
#include "asterfort/tecach.h"
#include "asterfort/utmess.h"
#include "asterfort/Behaviour_type.h"
!
    character(len=16), intent(in) :: option, nomte
!
! --------------------------------------------------------------------------------------------------
!
! Elementary computation
!
! Element: MECA_CABLE_CATE (modelisation CABLE_CATENAIRE): exact elastic catenary
!
! Options: FULL_MECA, RAPH_MECA, RIGI_MECA_TANG, FORC_NODA, RIGI_GEOM,
!          CHAR_MECA_SR1D1D, CHAR_MECA_SF1D1D, RIGI_MECA_SR1D1D, RIGI_MECA_SF1D1D,
!          CHAR_MECA_FR1D1D, CHAR_MECA_FF1D1D (refused)
!
! --------------------------------------------------------------------------------------------------
!
! The element is a whole cable span between its two nodes: an elastic catenary (Irvine) of
! unstrained length L0, axial rigidity EA = E A and weight w = rho A |g| per unit unstrained
! length, g the gravity vector of the material (CABLE: PESA_X, PESA_Y, PESA_Z). Its weight is
! part of the element: the gravity load (PESANTEUR) does not apply to it.
!
! L0 is the length of the catenary through the two nodes of the mesh under the horizontal
! tension N_INIT (CARA_ELEM, CABLE): the mesh is the found shape. For a vertical chord of the
! mesh (hanger), N_INIT is the tension at the lower end Tb and the straight cable of length
! L = L0 + (Tb L0 + w L0**2/2)/EA gives L0 = 2 L/(a + sqrt(a**2 + 2 w L/EA)), a = 1 + Tb/EA.
!
! At the current positions, with e_z = -g/|g| (up), the chord d = x2 - x1 splits into its
! horizontal part l e_h and its rise dz = d . e_z. The catenary spanning (l, dz) gives (H, V1),
! V2 = V1 + w L0; the forces of the cable on its nodes are
!     f1 = H e_h + V1 e_z,  f2 = -(H e_h + V2 e_z),
! and the internal forces are -f1, -f2. The tangent is K = [[k, -k], [-k, k]] with
!     k = K_hh e_h e_h + K_hz (e_h e_z + e_z e_h) + K_zz e_z e_z + (H / l) e_t e_t,
! (K_hh, K_hz, K_zz) the inverse of the flexibility d(l, dz)/d(H, V1) and e_t = e_h x e_z:
! the last term is the exact out-of-plane (pendulum) stiffness.
!
! Vertical chord (l <= 1e-10 |d|): H = 0 and V is constant in sign; the rise gives
!     dz = (V1 L0 + w L0**2/2)/EA + sign(dz) L0,
! so V1 in closed form; the cable must be taut (no zero of V), otherwise codret = 1. Both
! horizontal directions then share the stiffness K_hh = 1/f11(H = 0), with
!     f11(H = 0) = log(Ttop/Tb)/w + L0/EA,  K_zz = EA/L0,
! the limit of the general case (H/l -> K_hh), and the horizontal forces are K_hh l e_h,
! exact to first order in l.
!
! SIEF_ELGA (one point): N = (T1 + T2) / 2; internal variable: H.
!
! RIGI_GEOM (CALC_MATR_ELEM, as for the CABLE element) is the whole tangent K at the
! displacement PDEPLPR, for the vibration modes about an equilibrium state.
!
! Distributed load (FORCE_POUTRE, follower: TYPE_CHARGE='SUIV'). The load q(s), force per
! unit unstrained length, global components FX, FY, FZ, enters the equation of the
! catenary: with the weight, the cable carries p(s) = -w e_z + q(s). The internal forces
! (FULL_MECA...) are those of the weight alone, f_w; the load vector is the exact difference
!     CHAR_MECA_S*1D1D:  F = f_w - f_(w+q),
! so that the residual f_w - F is f_(w+q), at the current geometry, and the load matrix is
!     RIGI_MECA_S*1D1D:  K_(w+q) - K_w,
! added to the tangent. The multiplier lambda of the load (FONC_MULT at the current time,
! PCOEFFR) is applied by code_aster to the load vector and matrix after their computation;
! the catenary is not linear in the load, so the element computes them under lambda q and
! returns
!     F = (f_w - f_(w+lambda q)) / lambda,  K = (K_(w+lambda q) - K_w) / lambda,
! exact once multiplied by lambda (zero for lambda = 0). Local components (N, VY, VZ) refer
! to the frame of the mesh chord: x along the chord, y = e_z x x horizontal, z = x x y
! (cate_frame); the load stays fixed in space.
!   - values: q is uniform, the catenary is exact in the plane of the chord and of p, with
!     e_z' = -p/|p| and w' = |p| in the formulas above;
!   - functions: as for beams (te0161), evaluated at the current position of the point
!     (X, Y, Z), with the current chord (DX, DY, DZ), the nodal velocities and
!     accelerations interpolated along the cable (VITE_*, ACCE_*, PVITPLU, PACCPLU) and
!     INST; with TYPE_CHARGE='VENT', FX, FY, FZ give the force f of a wind normal to the
!     cable, acting on the current tangent t as q = (|f_n|/|f|) f_n, f_n = f - (f.t) t.
!     The load matrix includes the derivatives by the velocity and by the acceleration,
!     times those of the time scheme, dv/du and da/du (PCOEFDY).
!     The load depends on the shape: shooting on N0 with exact sensitivities
!     (cable_cate_module, cate_shoot); the 6 x 6 tangent is not symmetric.
! The load matrix is stored not symmetric (PMATUNS). The dead form (CHAR_MECA_FR1D1D,
! FF1D1D) is refused: the load is part of the catenary.
!
! --------------------------------------------------------------------------------------------------
!
    character(len=8), parameter :: valp(2) = (/'SECT', 'TENS'/)
    character(len=16) :: nomres(3), defo_comp, rela_comp
    integer(kind=8) :: icodre(3), igeom, imate, idepm, idepp, ivectu, imatuu, icontp, ivarip
    integer(kind=8) :: icoret, iret, codret, ii, jj, imat, ier, iforc, itemps, icoef
    integer(kind=8) :: ivite, iacce
    real(kind=8) :: valres(3), valr(2), x(3, 2), x1m(3), x2m(3), d(3), gv(3), gn, ez(3)
    real(kind=8) :: e, rho, aire, h0, ea, w
    real(kind=8) :: k(3, 3), kq(3, 3), kel(6, 6), fint(6), fq(6), kw(6, 6)
    aster_logical :: lLoad, lFunc, lWind
    aster_logical :: lVect, lMatr, lVari, lSigm
    type(cate_elem) :: el
    type(cate_state) :: st, stq
    character(len=16), pointer :: compor(:) => null()
!
    codret = 0
    lMatr = ASTER_FALSE
    lVect = ASTER_TRUE
    lVari = ASTER_FALSE
    lSigm = ASTER_FALSE
    lLoad = ASTER_FALSE
    lFunc = ASTER_FALSE
    lWind = ASTER_FALSE
    if (option .eq. 'CHAR_MECA_FR1D1D' .or. option .eq. 'CHAR_MECA_FF1D1D') then
        call utmess('F', 'CABLECATE_5')
    end if
!
! - Geometry and displacements
!
    call jevech('PGEOMER', 'L', igeom)
    call jevech('PMATERC', 'L', imate)
    x(:, 1) = zr(igeom:igeom+2)
    x(:, 2) = zr(igeom+3:igeom+5)
    x1m = x(:, 1)
    x2m = x(:, 2)
    if (option .eq. 'FORC_NODA') then
        call jevech('PDEPLAR', 'L', idepm)
        do ii = 1, 2
            x(:, ii) = x(:, ii)+zr(idepm+3*(ii-1):idepm+3*ii-1)
        end do
    else if (option .eq. 'RIGI_GEOM') then
        lMatr = ASTER_TRUE
        lVect = ASTER_FALSE
        call jevech('PDEPLPR', 'L', idepp)
        do ii = 1, 2
            x(:, ii) = x(:, ii)+zr(idepp+3*(ii-1):idepp+3*ii-1)
        end do
    else
        call jevech('PDEPLMR', 'L', idepm)
        call jevech('PDEPLPR', 'L', idepp)
        if (option(6:9) .eq. 'MECA' .and. option(13:16) .eq. '1D1D') then
            lLoad = ASTER_TRUE
            lFunc = option(12:12) .eq. 'F'
            lMatr = option(1:4) .eq. 'RIGI'
            lVect = .not. lMatr
        else
            call jevech('PCOMPOR', 'L', vk16=compor)
            rela_comp = compor(RELA_NAME)
            defo_comp = compor(DEFO)
            if (rela_comp(1:5) .ne. 'CABLE') call utmess('F', 'ELEMENTS3_37', sk=rela_comp)
            if (defo_comp .ne. 'GROT_GDEP') call utmess('F', 'ELEMENTS3_38', sk=defo_comp)
            call behaviourOption(option, compor, lMatr, lVect, lVari, lSigm, codret)
        end if
        do ii = 1, 2
            x(:, ii) = x(:, ii)+zr(idepm+3*(ii-1):idepm+3*ii-1)+ &
                       zr(idepp+3*(ii-1):idepp+3*ii-1)
        end do
    end if
!
! - Material, section, gravity
!
    nomres(1) = 'E'
    nomres(2) = 'RHO'
    call rcvalb('RIGI', 1, 1, '+', zi(imate), ' ', 'ELAS', 0, ' ', [0.d0], &
                2, nomres, valres, icodre, 1)
    e = valres(1)
    rho = valres(2)
    nomres(1) = 'PESA_X'
    nomres(2) = 'PESA_Y'
    nomres(3) = 'PESA_Z'
    call rcvalb('RIGI', 1, 1, '+', zi(imate), ' ', 'CABLE', 0, ' ', [0.d0], &
                3, nomres, gv, icodre, 0)
    do ii = 1, 3
        if (icodre(ii) .ne. 0) gv(ii) = 0.d0
    end do
    gn = norm2(gv)
    if (gn .le. 0.d0) call utmess('F', 'CABLECATE_1')
    ez = -gv/gn
    call get_value_mode_local('PCACABL', valp, valr, iret)
    ASSERT(iret .eq. 0)
    aire = valr(1)
    h0 = valr(2)
    if (h0 .le. 0.d0) call utmess('F', 'CABLECATE_2')
    ea = e*aire
    w = rho*aire*gn
!
! - Unstrained length from the mesh (found shape) and N_INIT
!
    call cate_init(x1m, x2m, ez, ea, w, h0, el)
!
! - Current state under the weight
!
    d = x(:, 2)-x(:, 1)
    call cate_uniform(el, ez, w, d, fint, k, st, ier)
    if (ier .ne. 0) then
        if (lLoad) then
! the state under the weight alone has no equilibrium: FULL_MECA reports it
            fint = 0.d0
            k = 0.d0
        else
            codret = 1
            goto 99
        end if
    else if (lLoad) then
!
! - Current state under the weight and the distributed load, times its multiplier
!
        call tecach('NNO', 'PCOEFFR', 'L', iret, iad=icoef)
        if (iret .eq. 0) el%coef = zr(icoef)
        if (lFunc) then
            call jevech('PFF1D1D', 'L', iforc)
            do ii = 4, 6
                if (zk8(iforc+ii-1) .ne. '&FOZERO') call utmess('F', 'CABLECATE_6')
            end do
            lWind = zk8(iforc+6) .eq. 'VENT'
            el%lfunc = ASTER_TRUE
            el%lwind = lWind
            el%fname = zk8(iforc:iforc+2)
            call tecach('NNO', 'PINSTR', 'L', iret, iad=itemps)
            if (iret .eq. 0) el%inst = zr(itemps)
            if (zk8(iforc+6) .eq. 'LOCAL') call cate_frame(el)
! current state for the functions
            el%x1c = x(:, 1)
            el%dc = d
            call tecach('NNO', 'PVITPLU', 'L', iret, iad=ivite)
            if (iret .eq. 0) then
                el%vit(:, 1) = zr(ivite:ivite+2)
                el%vit(:, 2) = zr(ivite+3:ivite+5)
            end if
            call tecach('NNO', 'PACCPLU', 'L', iret, iad=iacce)
            if (iret .eq. 0) then
                el%acc(:, 1) = zr(iacce:iacce+2)
                el%acc(:, 2) = zr(iacce+3:iacce+5)
            end if
            if (lMatr) then
                call tecach('NNO', 'PCOEFDY', 'L', iret, iad=icoef)
                if (iret .eq. 0) then
                    el%cv = zr(icoef)
                    el%ca = zr(icoef+1)
                end if
            end if
        else
            call jevech('PFR1D1D', 'L', iforc)
            if (norm2(zr(iforc+3:iforc+5)) .gt. 0.d0) call utmess('F', 'CABLECATE_6')
            if (abs(zr(iforc+6)) .gt. 1.001d0) call utmess('F', 'CABLECATE_6')
            el%qc = zr(iforc:iforc+2)
            if (abs(zr(iforc+6)) .gt. 0.5d0) then
                call cate_frame(el)
                el%qc = matmul(el%rl, el%qc)
            end if
        end if
        if (el%coef .eq. 0.d0) then
            fint = 0.d0
            k = 0.d0
        else if (lFunc) then
            call cate_shoot(el, d, fq, kw, stq, ier)
            if (ier .ne. 0) call utmess('F', 'CABLECATE_7')
            fint = (fint-fq)/el%coef
            kel(1:3, 1:3) = k
            kel(4:6, 4:6) = k
            kel(1:3, 4:6) = -k
            kel(4:6, 1:3) = -k
            kw = (kw-kel)/el%coef
        else
            call cate_loaded(el, d, fq, kq, stq, ier)
            if (ier .ne. 0) call utmess('F', 'CABLECATE_7')
            fint = (fint-fq)/el%coef
            k = (kq-k)/el%coef
        end if
    end if
!
    if (lMatr) then
        if (lFunc .and. el%coef .ne. 0.d0) then
            kel = kw
        else
            kel(1:3, 1:3) = k
            kel(4:6, 4:6) = k
            kel(1:3, 4:6) = -k
            kel(4:6, 1:3) = -k
        end if
        if (lLoad) then
! load matrix, not symmetric (wind): row by row
            call jevech('PMATUNS', 'E', imatuu)
            do ii = 1, 6
                do jj = 1, 6
                    zr(imatuu+6*(ii-1)+jj-1) = kel(ii, jj)
                end do
            end do
        else
            call jevech('PMATUUR', 'E', imatuu)
            imat = imatuu-1
            do ii = 1, 6
                do jj = 1, ii
                    imat = imat+1
                    zr(imat) = kel(ii, jj)
                end do
            end do
        end if
    end if
    if (lVect) then
        call jevech('PVECTUR', 'E', ivectu)
        zr(ivectu:ivectu+5) = fint
    end if
    if (lSigm) then
        call jevech('PCONTPR', 'E', icontp)
        zr(icontp) = 0.5d0*(sqrt(st%hh**2+st%va**2)+sqrt(st%hh**2+st%vb**2))
    end if
    if (lVari) then
        call jevech('PVARIPR', 'E', ivarip)
        zr(ivarip) = st%hh
    end if
!
99  continue
    if (lSigm) then
        call jevech('PCODRET', 'E', icoret)
        zi(icoret) = codret
    end if
!
end subroutine te0058
