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
! CALC_EFFORT_TANG: increments of the internal forces (SIEF_ELGA) produced
! by displacement increments du about an equilibrium state u of a nonlinear
! result, linearised by central difference of the behaviour integration:
!
!     dS = (S(u + h du) - S(u - h du)) / (2 h),
!
! h being PAS_RELATIF times the diagonal of the mesh over max|du|. The
! fields du are those of an evol_elas, e.g. the influence lines computed on
! the matrix of CALC_MATR_TANG; the result keeps their storage indexes.
!
subroutine op0096()
    use tangent_module, only: tang_state_t, tang_state_read, tang_elem, tang_incr_shell
    implicit none
#include "asterf_types.h"
#include "jeveux.h"
#include "asterc/getres.h"
#include "asterfort/copisd.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/getvid.h"
#include "asterfort/getvr8.h"
#include "asterfort/infmaj.h"
#include "asterfort/jedema.h"
#include "asterfort/jelira.h"
#include "asterfort/jemarq.h"
#include "asterfort/jeveuo.h"
#include "asterfort/rsadpa.h"
#include "asterfort/rscrsd.h"
#include "asterfort/rsexch.h"
#include "asterfort/rsnoch.h"
#include "asterfort/rsorac.h"
#include "asterfort/utmess.h"
!
    character(len=8) :: resout, resetat, resdu, mesh, k8b
    character(len=16) :: concep, nomcmd
    character(len=19) :: du, chout
    character(len=19), parameter :: dincr = '&&OP0096.DINCR', dshell = '&&OP0096.DSHELL'
    character(len=19), parameter :: sigp = '&&OP0096.SIGP', sigm = '&&OP0096.SIGM'
    type(tang_state_t) :: st
    integer(kind=8) :: n, nbordr, i, iordr, iret, nbno, ino, neq, nval, ladpa, ladpa2
    integer(kind=8) :: tord(1)
    integer(kind=8), allocatable :: ordr(:)
    real(kind=8) :: pas, diag, xmin(3), xmax(3), umax, h
    real(kind=8), pointer :: coor(:) => null(), vdu(:) => null(), vinc(:) => null()
    real(kind=8), pointer :: vp(:) => null(), vm(:) => null(), vo(:) => null()
    complex(kind=8) :: c16b
!
    call jemarq()
    call infmaj()
    call getres(resout, concep, nomcmd)
    call getvid('ETAT', 'RESULTAT', iocc=1, scal=resetat, nbret=n)
    call getvid(' ', 'RESULTAT', scal=resdu, nbret=n)
    call getvr8(' ', 'PAS_RELATIF', scal=pas, nbret=n)
!
    call tang_state_read(resetat, 'ETAT', st)
!
! - Size of the mesh
    call dismoi('NOM_MAILLA', st%model, 'MODELE', repk=mesh)
    call dismoi('NB_NO_MAILLA', mesh, 'MAILLAGE', repi=nbno)
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
    xmin = coor(1:3)
    xmax = coor(1:3)
    do ino = 2, nbno
        xmin = min(xmin, coor(3*ino-2:3*ino))
        xmax = max(xmax, coor(3*ino-2:3*ino))
    end do
    diag = sqrt(sum((xmax-xmin)**2))
!
! - Storage indexes of the increments
    call rsorac(resdu, 'LONUTI', 0_8, 0.d0, k8b, c16b, 0.d0, 'ABSOLU', tord, 1_8, n)
    nbordr = tord(1)
    allocate (ordr(nbordr))
    call rsorac(resdu, 'TOUT_ORDRE', 0_8, 0.d0, k8b, c16b, 0.d0, 'ABSOLU', ordr, nbordr, n)
    call rscrsd('G', resout, 'EVOL_NOLI', nbordr)
!
    do i = 1, nbordr
        iordr = ordr(i)
        call rsexch(' ', resdu, 'DEPL', iordr, du, iret)
        if (iret .ne. 0) call utmess('F', 'TANGENT_6', si=iordr)
        call jeveuo(du//'.VALE', 'L', vr=vdu)
        call jelira(du//'.VALE', 'LONMAX', neq)
        umax = maxval(abs(vdu(1:neq)))
! ----- a zero increment (unit load on a fixed node) gives zero increments
        if (umax .le. 0.d0) umax = 1.d0
        h = pas*diag/umax
!
! ----- Internal forces at u + h du and u - h du
        call detrsd('CHAMP_GD', dincr)
        call copisd('CHAMP_GD', 'V', du, dincr)
        call jeveuo(dincr//'.VALE', 'E', vr=vinc)
        vinc(1:neq) = h*vdu(1:neq)
        call tang_incr_shell(st, dincr, dshell)
        call tang_elem(st, 'RAPH_MECA', dshell, ' ', sigp)
        call jeveuo(dincr//'.VALE', 'E', vr=vinc)
        vinc(1:neq) = -h*vdu(1:neq)
        call tang_incr_shell(st, dincr, dshell)
        call tang_elem(st, 'RAPH_MECA', dshell, ' ', sigm)
!
! ----- Stored fields: the increment, the linearised stresses, the behaviour
        call rsexch(' ', resout, 'DEPL', iordr, chout, iret)
        call copisd('CHAMP_GD', 'G', du, chout)
        call rsnoch(resout, 'DEPL', iordr)
        call rsexch(' ', resout, 'SIEF_ELGA', iordr, chout, iret)
        call copisd('CHAMP_GD', 'G', sigp, chout)
        call jeveuo(chout//'.CELV', 'E', vr=vo)
        call jelira(chout//'.CELV', 'LONMAX', nval)
        call jeveuo(sigp//'.CELV', 'L', vr=vp)
        call jeveuo(sigm//'.CELV', 'L', vr=vm)
        vo(1:nval) = (vp(1:nval)-vm(1:nval))/(2.d0*h)
        call rsnoch(resout, 'SIEF_ELGA', iordr)
        call rsexch(' ', resout, 'COMPORTEMENT', iordr, chout, iret)
        call copisd('CHAMP_GD', 'G', st%compor, chout)
        call rsnoch(resout, 'COMPORTEMENT', iordr)
!
        call rsadpa(resdu, 'L', 1_8, 'INST', iordr, 0_8, sjv=ladpa)
        call rsadpa(resout, 'E', 1_8, 'INST', iordr, 0_8, sjv=ladpa2)
        zr(ladpa2) = zr(ladpa)
        call rsadpa(resout, 'E', 1_8, 'MODELE', iordr, 0_8, sjv=ladpa)
        zk8(ladpa) = st%model
        call rsadpa(resout, 'E', 1_8, 'CHAMPMAT', iordr, 0_8, sjv=ladpa)
        zk8(ladpa) = st%chmat
        call rsadpa(resout, 'E', 1_8, 'CARAELEM', iordr, 0_8, sjv=ladpa)
        zk8(ladpa) = st%cara
    end do
!
    deallocate (ordr)
    call detrsd('CHAMP_GD', dincr)
    call detrsd('CHAMP_GD', dshell)
    call detrsd('CHAMP_GD', sigp)
    call detrsd('CHAMP_GD', sigm)
    call jedema()
end subroutine
