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
subroutine cable_load_matr()
!
    use cable_cate_module, only: wind_part
!
    implicit none
!
#include "asterf_types.h"
#include "jeveux.h"
#include "asterfort/biline.h"
#include "asterfort/elrefe_info.h"
#include "asterfort/fointe.h"
#include "asterfort/jevech.h"
#include "asterfort/jevete.h"
#include "asterfort/tecach.h"
!
! --------------------------------------------------------------------------------------------------
!
! Elementary computation
!
! Element: MECA_CABLE
! Option : RIGI_MECA_SF1D1D
!
! --------------------------------------------------------------------------------------------------
!
! Tangent matrix of the follower distributed load given by functions, whose vector is computed
! by te0161 (CHAR_MECA_SF1D1D):
!     F_n = sum_g w_g N_n(g) q(x_g, d, v_g, a_g, t),
! w_g the weights on the initial length, x_g, v_g, a_g the current position, velocity and
! acceleration at the Gauss point g, d = x2 - x1 (DX, DY, DZ). The load q is the force f of the
! functions or, with TYPE_CHARGE='VENT', q = (|f_n|/|f|) f_n, f_n = f - (f.t) t, t = d/|d|.
! With dv/du = cv and da/du = ca in the time scheme (PCOEFDY, zero in statics),
!     K_nm = -dF_n/du_m = -sum_g w_g N_n [N_m (q_x + cv q_v + ca q_a) + s_m q_d],
! s_1 = -1, s_2 = 1, not symmetric (PMATUNS). The derivatives of the functions are central
! differences; that of the wind by the tangent is analytic.
!
! --------------------------------------------------------------------------------------------------
!
    character(len=8), parameter :: nompar(13) = (/'X     ', 'Y     ', 'Z     ', 'DX    ', &
                                                  'DY    ', 'DZ    ', 'VITE_X', 'VITE_Y', &
                                                  'VITE_Z', 'ACCE_X', 'ACCE_Y', 'ACCE_Z', &
                                                  'INST  '/)
    integer(kind=8) :: nno, nnos, npg, ndim, ipoids, ivf, idfdk, jgano, iyty, nordre
    integer(kind=8) :: igeom, iforc, idepm, idepp, imatuu, iad, iret, nbpar
    integer(kind=8) :: kp, ic, jc, n, m, ig
    aster_logical :: lWind
    real(kind=8) :: x(3, 2), v(3, 2), a(3, 2), cdy(2), valpar(13), d(3), f(3), q(3), jd(3, 3)
    real(kind=8) :: dq(3, 3, 4), dum(3, 3), coef, h, s(2), nn(2), kel(6, 6)
!
    call elrefe_info(fami='RIGI', ndim=ndim, nno=nno, nnos=nnos, npg=npg, &
                     jpoids=ipoids, jvf=ivf, jdfde=idfdk, jgano=jgano)
    call jevete('&INEL.CABPOU.YTY', 'L', iyty)
    nordre = 3*nno
    call jevech('PGEOMER', 'L', igeom)
    call jevech('PDEPLMR', 'L', idepm)
    call jevech('PDEPLPR', 'L', idepp)
    call jevech('PFF1D1D', 'L', iforc)
    lWind = zk8(iforc+6) .eq. 'VENT'
    v = 0.d0
    a = 0.d0
    cdy = 0.d0
    valpar = 0.d0
    nbpar = 12
    call tecach('NNO', 'PINSTR', 'L', iret, iad=iad)
    if (iret .eq. 0) then
        nbpar = 13
        valpar(13) = zr(iad)
    end if
    x = reshape(zr(igeom:igeom+5)+zr(idepm:idepm+5)+zr(idepp:idepp+5), (/3, 2/))
    call tecach('NNO', 'PVITPLU', 'L', iret, iad=iad)
    if (iret .eq. 0) v = reshape(zr(iad:iad+5), (/3, 2/))
    call tecach('NNO', 'PACCPLU', 'L', iret, iad=iad)
    if (iret .eq. 0) a = reshape(zr(iad:iad+5), (/3, 2/))
    call tecach('NNO', 'PCOEFDY', 'L', iret, iad=iad)
    if (iret .eq. 0) cdy = zr(iad:iad+1)
    d = x(:, 2)-x(:, 1)
    s = (/-1.d0, 1.d0/)
!
    kel = 0.d0
    do kp = 1, npg
        nn = zr(ivf+(kp-1)*nno:ivf+(kp-1)*nno+1)
        valpar(1:3) = matmul(x, nn)
        valpar(4:6) = d
        valpar(7:9) = matmul(v, nn)
        valpar(10:12) = matmul(a, nn)
!       derivatives of q by the position, the chord, the velocity and the acceleration
        dq = 0.d0
        do ig = 1, 4
            if (ig .ge. 3) then
                if (cdy(ig-2) .eq. 0.d0) cycle
            end if
            h = 1.d-6*max(1.d0, norm2(valpar(3*ig-2:3*ig)))
            do jc = 1, 3
                dq(:, jc, ig) = (load_of(3*(ig-1)+jc, h)-load_of(3*(ig-1)+jc, -h))/(2.d0*h)
            end do
        end do
        if (lWind) then
            call force_of(valpar, f)
            call wind_part(f, d, q, jd)
            dq(:, :, 2) = dq(:, :, 2)+jd
        end if
        dq(:, :, 1) = dq(:, :, 1)+cdy(1)*dq(:, :, 3)+cdy(2)*dq(:, :, 4)
        coef = zr(ipoids-1+kp)*sqrt(biline(nordre, zr(igeom), zr(iyty+(kp-1)*nordre*nordre), &
                                           zr(igeom)))
        do n = 1, 2
            do m = 1, 2
                do jc = 1, 3
                    do ic = 1, 3
                        kel(3*(n-1)+ic, 3*(m-1)+jc) = kel(3*(n-1)+ic, 3*(m-1)+jc)- &
                                                      coef*nn(n)*(nn(m)*dq(ic, jc, 1)+ &
                                                                  s(m)*dq(ic, jc, 2))
                    end do
                end do
            end do
        end do
    end do
!
    call jevech('PMATUNS', 'E', imatuu)
    do ic = 1, 6
        do jc = 1, 6
            zr(imatuu+6*(ic-1)+jc-1) = kel(ic, jc)
        end do
    end do
!
contains
!
! Force of the functions for the parameters val
    subroutine force_of(val, ff)
        real(kind=8), intent(in) :: val(13)
        real(kind=8), intent(out) :: ff(3)
        integer(kind=8) :: k, ier
        do k = 1, 3
            call fointe('FM', zk8(iforc+k-1), nbpar, nompar, val, ff(k), ier)
        end do
    end subroutine force_of
!
! Load q when the parameter ip is varied by dh, the direction of the cable being fixed
    function load_of(ip, dh) result(qq)
        integer(kind=8), intent(in) :: ip
        real(kind=8), intent(in) :: dh
        real(kind=8) :: qq(3), val(13), ff(3)
        val = valpar
        val(ip) = val(ip)+dh
        call force_of(val, ff)
        qq = ff
        if (lWind) call wind_part(ff, d, qq, dum)
    end function load_of
!
end subroutine cable_load_matr
