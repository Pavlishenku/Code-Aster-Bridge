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

subroutine op0198()
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEURS CALC_LIGNE_INFL ET CALC_SURF_INFL
!
!     A unit force of direction DIRECTION visits, one after the other, the
!     nodes of an ordered group of nodes (the travel path). The stiffness
!     matrix is factorized once; the right-hand sides of all positions are
!     solved by blocks. For each position the result (EVOL_ELAS) stores:
!       - DEPL      : the displacement field,
!       - REAC_NODA : the support reactions K.u - F, recovered from the
!                     Lagrange multipliers: the physical rows of K.u + B'.l = F
!                     give K.u - F = -B'.l = -(A.[0 ; l]) on those rows;
!                     on the rows eliminated by AFFE_CHAR_CINE (zero imposed
!                     values: u = 0 there), K(e, :).u - F(e) from the column
!                     e of the assembled matrix (K symmetric),
!       - INST      : the curvilinear abscissa of the loaded node along the
!                     path (sum of the chords between consecutive nodes).
!     CALC_SURF_INFL: the nodes form a grid over the deck (any order) and
!     INST is the rank of the loaded node in the group; CALC_TRAFIC maps the
!     ranks back to the node coordinates (influence surface).
!     With EFFET (CALC_LIGNE_INFL), the influence lines of the given effects
!     are computed by the Muller-Breslau principle instead (linfmb): a table;
!     with EFFET (CALC_SURF_INFL), the influence surfaces of the effects, by
!     one adjoint solution per effect (surfef): a table.
!     Influence lines are then read with RECU_FONCTION (functions of INST);
!     the generalized forces follow from CALC_CHAMP (EFGE_ELNO): the load
!     being nodal, they are exact from the displacements.
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getres.h"
#include "asterc/r8prem.h"
#include "asterfort/cresol.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterc/getfac.h"
#include "asterfort/getvid.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/infniv.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/isParallelMesh.h"
#include "asterfort/jedema.h"
#include "asterfort/jedetr.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelibe.h"
#include "asterfort/jelira.h"
#include "asterfort/jemarq.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/linfmb.h"
#include "asterfort/mrmult.h"
#include "asterfort/mtcopy.h"
#include "asterfort/mtdefs.h"
#include "asterfort/mtdscr.h"
#include "asterfort/posddl.h"
#include "asterfort/preres.h"
#include "asterfort/resoud.h"
#include "asterfort/rsadpa.h"
#include "asterfort/rscrsd.h"
#include "asterfort/rsexch.h"
#include "asterfort/rsnoch.h"
#include "asterfort/surfef.h"
#include "asterfort/utmess.h"
#include "asterfort/vtcrem.h"
#include "asterfort/wkvect.h"
!
    integer(kind=8) :: ifm, niv, iret, nbret, neq, nbno, ino, k, ieq, nunoe
    integer(kind=8) :: lmatr, jrefa, jsol, jwrk, jrea, jlist, jgrp, lvale, ladpa
    integer(kind=8) :: nbatch, batch, ib, ifirst, ilag, nblag, jlag, neff
    real(kind=8) :: dire(3), dnorm, dist, dx(3)
    complex(kind=8) :: cbid
    character(len=8) :: resu, mesh, model, chmat, carael, nono, nono2
    character(len=8) :: cmpnam(3)
    character(len=14) :: nume
    character(len=16) :: concep, k16bid
    character(len=19) :: raide, raidfa, matpre, solveu, chamno
    character(len=24) :: grno, grpnam, kval(2)
    integer(kind=8), pointer :: deeq(:) => null()
    integer(kind=8), pointer :: slvi(:) => null()
    character(len=24), pointer :: slvk(:) => null()
    real(kind=8), pointer :: coor(:) => null()
    real(kind=8), pointer :: absc(:) => null()
    aster_logical :: lsurf, lcine
    character(len=19) :: vcine
    real(kind=8) :: rr
    real(kind=8), pointer :: vcin(:) => null()
    integer(kind=8), pointer :: ccid(:) => null()
    real(kind=8), allocatable :: colk(:)
    integer(kind=8), pointer :: eqpos(:) => null()
! ----------------------------------------------------------------------
    call jemarq()
    call infmaj()
    call infniv(ifm, niv)
    cbid = dcmplx(0.d0, 0.d0)
    cmpnam = (/'DX', 'DY', 'DZ'/)
!
! - Input data
!
    call getres(resu, concep, k16bid)
    lsurf = k16bid .eq. 'CALC_SURF_INFL'
    call getvid(' ', 'MATR_RIGI', scal=raide, nbret=nbret)
    chmat = ' '
    carael = ' '
    call getvid(' ', 'CHAM_MATER', scal=chmat, nbret=nbret)
    call getvid(' ', 'CARA_ELEM', scal=carael, nbret=nbret)
    call getvtx(' ', 'GROUP_NO', scal=grno, nbret=nbret)
    call getvr8(' ', 'DIRECTION', nbval=3, vect=dire, nbret=nbret)
    dnorm = sqrt(dire(1)**2+dire(2)**2+dire(3)**2)
    if (dnorm .le. r8prem()) then
        call utmess('F', 'LIGNEINFL_1')
    end if
    dire(1:3) = dire(1:3)/dnorm
!
    call dismoi('NOM_MAILLA', raide, 'MATR_ASSE', repk=mesh)
    call dismoi('NOM_NUME_DDL', raide, 'MATR_ASSE', repk=nume)
    call dismoi('NB_EQUA', raide, 'MATR_ASSE', repi=neq)
    call dismoi('NOM_MODELE', raide, 'MATR_ASSE', repk=model)
    if (isParallelMesh(mesh)) then
        call utmess('F', 'SUPERVIS_7', sk=k16bid)
    end if
!
! - EFFET: influence lines of given effects by the Muller-Breslau principle,
!   influence surfaces by the adjoint solution
!
    call getfac('EFFET', neff)
    if (neff .gt. 0) then
        if (lsurf) then
            call surfef(raide, chmat, carael, grno, dire, resu)
        else
            call linfmb(raide, chmat, carael, grno, dire, resu)
        end if
        call jedema()
        goto 999
    end if
!
! - Boundary conditions eliminated by AFFE_CHAR_CINE: zero imposed values
!
    call jeexin(raide//'.CCID', iret)
    lcine = iret .ne. 0
    vcine = ' '
    if (lcine) then
        vcine = '&&OP0198.VCINE'
        call vtcrem(vcine, raide, 'V', 'R')
        call jeveuo(vcine//'.VALE', 'E', vr=vcin)
        vcin(:) = 0.d0
    end if
!
! - Ordered nodes of the travel path and their curvilinear abscissa
!
    grpnam = mesh//'.GROUPENO'
    call jeexin(jexnom(grpnam, grno), iret)
    if (iret .eq. 0) then
        kval(1) = grno
        kval(2) = mesh
        call utmess('F', 'LIGNEINFL_3', nk=2, valk=kval)
    end if
    call jelira(jexnom(grpnam, grno), 'LONUTI', nbno)
    if (nbno .lt. 2) then
        call utmess('F', 'LIGNEINFL_4', sk=grno)
    end if
    call jeveuo(jexnom(grpnam, grno), 'L', jgrp)
    call wkvect('&&OP0198.LISTE_NOEUDS', 'V V I', nbno, jlist)
    do ino = 1, nbno
        zi(jlist-1+ino) = zi(jgrp-1+ino)
    end do
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
    allocate (absc(nbno))
    absc(1) = 0.d0
    if (lsurf) then
        do ino = 1, nbno
            absc(ino) = dble(ino)
        end do
    end if
    do ino = 2, nbno
        if (lsurf) exit
        do k = 1, 3
            dx(k) = coor(3*(zi(jlist-1+ino)-1)+k)-coor(3*(zi(jlist-1+ino-1)-1)+k)
        end do
        dist = sqrt(dx(1)**2+dx(2)**2+dx(3)**2)
        if (dist .le. r8prem()) then
            nono = int_to_char8(zi(jlist-1+ino-1))
            nono2 = int_to_char8(zi(jlist-1+ino))
            kval(1) = nono
            kval(2) = nono2
            call utmess('F', 'LIGNEINFL_5', nk=2, valk=kval)
        end if
        absc(ino) = absc(ino-1)+dist
    end do
    if (lsurf) then
        call utmess('I', 'LIGNEINFL_8', sk=grno, si=nbno)
    else
        call utmess('I', 'LIGNEINFL_7', sk=grno, si=nbno, sr=absc(nbno))
    end if
!
! - Equations loaded by the unit force at each node
!
    allocate (eqpos(3*nbno))
    eqpos(:) = 0
    do ino = 1, nbno
        nono = int_to_char8(zi(jlist-1+ino))
        do k = 1, 3
            if (abs(dire(k)) .gt. r8prem()) then
                call posddl('NUME_DDL', nume, nono, cmpnam(k), nunoe, ieq)
                if (ieq .eq. 0) then
                    kval(1) = nono
                    kval(2) = cmpnam(k)
                    call utmess('F', 'LIGNEINFL_6', nk=2, valk=kval)
                end if
                eqpos(3*(ino-1)+k) = ieq
            end if
        end do
    end do
!
! - Right-hand sides: one column per position
!
    call wkvect('&&OP0198.SOLUTIONS', 'V V R', neq*nbno, jsol)
    do ino = 1, nbno
        do k = 1, 3
            ieq = eqpos(3*(ino-1)+k)
            if (ieq .ne. 0) zr(jsol-1+neq*(ino-1)+ieq) = dire(k)
        end do
    end do
!
! - Factorization of a copy of the stiffness matrix
!
    solveu = '&&OP0198.SOLVEUR'
    call cresol(solveu)
    raidfa = '&&OP0198.RAIDFA'
    matpre = '&&OP0198.MATPRE'
    call mtdefs(raidfa, raide, 'V', ' ')
    call mtcopy(raide, raidfa, iret)
    call mtdscr(raidfa)
    call jeveuo(raidfa(1:19)//'.REFA', 'E', jrefa)
    zk24(jrefa-1+7) = solveu
    call preres(solveu, 'V', iret, matpre, raidfa, nbret, -9999)
    if (iret .eq. 2) then
        call utmess('F', 'ALGELINE4_37', sk=raide)
    end if
!
! - Solve by blocks of right-hand sides
!
    call jeveuo(solveu//'.SLVK', 'L', vk24=slvk)
    batch = min(32_8, nbno)
    if (slvk(1) (1:5) .eq. 'MUMPS') then
        call jeveuo(solveu//'.SLVI', 'L', vi=slvi)
        batch = min(max(abs(slvi(8)), 1_8), nbno)
    end if
    nbatch = (nbno+batch-1)/batch
    do ib = 1, nbatch
        ifirst = batch*(ib-1)+1
        call resoud(raidfa, matpre, solveu, vcine, min(batch, nbno-ifirst+1), &
                    ' ', ' ', ' ', zr(jsol+neq*(ifirst-1)), [cbid], &
                    ' ', .true._1, 0_8, iret)
    end do
!
! - Lagrange equations
!
    call jeveuo(nume//'.NUME.DEEQ', 'L', vi=deeq)
    nblag = 0
    do ieq = 1, neq
        if (deeq(2*ieq) .le. 0) nblag = nblag+1
    end do
    call wkvect('&&OP0198.LAGR', 'V V I', max(nblag, 1_8), jlag)
    ilag = 0
    do ieq = 1, neq
        if (deeq(2*ieq) .le. 0) then
            ilag = ilag+1
            zi(jlag-1+ilag) = ieq
        end if
    end do
!
! - Reactions: K.u - F = -(A.[0 ; l]) on the physical rows
!
    call mtdscr(raide)
    call jeveuo(raide//'.&INT', 'L', lmatr)
    call wkvect('&&OP0198.TRAVAIL', 'V V R', neq, jwrk)
    call wkvect('&&OP0198.REACTIONS', 'V V R', neq*nbno, jrea)
    do ino = 1, nbno
        do ieq = 1, neq
            zr(jwrk-1+ieq) = 0.d0
        end do
        do ilag = 1, nblag
            ieq = zi(jlag-1+ilag)
            zr(jwrk-1+ieq) = zr(jsol-1+neq*(ino-1)+ieq)
        end do
        call mrmult('ZERO', lmatr, zr(jwrk), zr(jrea+neq*(ino-1)), 1_8, .true._1)
        do ieq = 1, neq
            zr(jrea-1+neq*(ino-1)+ieq) = -zr(jrea-1+neq*(ino-1)+ieq)
        end do
        do ilag = 1, nblag
            ieq = zi(jlag-1+ilag)
            zr(jrea-1+neq*(ino-1)+ieq) = 0.d0
            zr(jsol-1+neq*(ino-1)+ieq) = 0.d0
        end do
    end do
!
! - Reactions on the eliminated rows: K(e, :).u - F(e), u(e) = 0, the
!   column K(:, e) by a product with e (eliminated rows of it are zero)
!
    if (lcine) then
        call jeveuo(raide//'.CCID', 'L', vi=ccid)
        allocate (colk(neq))
        do ieq = 1, neq
            if (ccid(ieq) .ne. 1) cycle
            zr(jwrk:jwrk+neq-1) = 0.d0
            zr(jwrk-1+ieq) = 1.d0
            call mrmult('ZERO', lmatr, zr(jwrk), colk, 1_8, .true._1)
            do ino = 1, nbno
                rr = dot_product(colk, zr(jsol+neq*(ino-1):jsol+neq*ino-1))
                do k = 1, 3
                    if (eqpos(3*(ino-1)+k) .eq. ieq) rr = rr-dire(k)
                end do
                zr(jrea-1+neq*(ino-1)+ieq) = rr
            end do
        end do
        deallocate (colk)
        call detrsd('CHAMP', vcine)
    end if
!
! - Storage
!
    call rscrsd('G', resu, 'EVOL_ELAS', nbno)
    do ino = 1, nbno
        call rsexch(' ', resu, 'DEPL', ino, chamno, iret)
        call vtcrem(chamno, raide, 'G', 'R')
        call jeveuo(chamno//'.VALE', 'E', lvale)
        do ieq = 1, neq
            zr(lvale-1+ieq) = zr(jsol-1+neq*(ino-1)+ieq)
        end do
        call jelibe(chamno//'.VALE')
        call rsnoch(resu, 'DEPL', ino)
!
        call rsexch(' ', resu, 'REAC_NODA', ino, chamno, iret)
        call vtcrem(chamno, raide, 'G', 'R')
        call jeveuo(chamno//'.VALE', 'E', lvale)
        do ieq = 1, neq
            zr(lvale-1+ieq) = zr(jrea-1+neq*(ino-1)+ieq)
        end do
        call jelibe(chamno//'.VALE')
        call rsnoch(resu, 'REAC_NODA', ino)
!
        call rsadpa(resu, 'E', 1_8, 'INST', ino, 0_8, sjv=ladpa)
        zr(ladpa) = absc(ino)
        call rsadpa(resu, 'E', 1_8, 'MODELE', ino, 0_8, sjv=ladpa)
        zk8(ladpa) = model
        call rsadpa(resu, 'E', 1_8, 'CHAMPMAT', ino, 0_8, sjv=ladpa)
        zk8(ladpa) = chmat
        call rsadpa(resu, 'E', 1_8, 'CARAELEM', ino, 0_8, sjv=ladpa)
        zk8(ladpa) = carael
        if (niv .ge. 2) then
            nono = int_to_char8(zi(jlist-1+ino))
            write (ifm, '(A,1X,A,I6,2X,A8,2X,A,ES14.6)') k16bid, 'position ', ino, nono, &
                'abscisse ', absc(ino)
        end if
    end do
!
    deallocate (absc)
    deallocate (eqpos)
    call jedetr('&&OP0198.LISTE_NOEUDS')
    call jedetr('&&OP0198.SOLUTIONS')
    call jedetr('&&OP0198.LAGR')
    call jedetr('&&OP0198.TRAVAIL')
    call jedetr('&&OP0198.REACTIONS')
    call jedema()
999 continue
end subroutine
