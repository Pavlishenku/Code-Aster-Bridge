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
module shell_effect_module
! ----------------------------------------------------------------------
!
!     Effects that are linear functions of the generalized forces at the
!     nodes of the cells (EFGE_ELNO), or of the nodal forces of the cells on
!     one side of a cut, and their conjugate loads:
!
!       - EFGE: a component at a node of a cell (mean over the cells of the
!         group that hold the node);
!       - SIGM: a stress of a homogeneous shell at one face, from the
!         generalized forces, sigma = N/t + 12 (M - e N) z/t**3 with
!         z = +t/2 (SUP), 0 (MOY), -t/2 (INF), e the offset of the mid-plane
!         (EXCENT);
!       - POINT_CHAUD: the structural stress at a weld toe, the stress along
!         DIRECTION read on the face at two or three points and extrapolated
!         to the toe by the polynomial through them (IIW recommendations,
!         Hobbacher: 0.4 t and 1.0 t; 0.4, 0.9 and 1.4 t; 0.5 and 1.5 t);
!       - COUPE: the resultant, at a point, of the forces that the part of
!         the structure beyond a line of nodes applies on the part GROUP_MA:
!         the nodal forces K_g.u of the cells of GROUP_MA on these nodes.
!
!     An effect Q = g.u has the influence a.F(p), a = K^-1 g (Betti). For the
!     first three, g is built from the element itself: the generalized forces
!     of the cell under unit displacements of its nodes, so that the
!     influence is that of EFGE_ELNO whatever the element. For COUPE,
!     g = K_g.v, v being the rigid displacement of the cut nodes conjugate to
!     the component.
!
! ----------------------------------------------------------------------
    implicit none
    private
#include "asterc/r8dgrd.h"
#include "asterf_types.h"
#include "jeveux.h"
#include "asterfort/asmatr.h"
#include "asterfort/calcul.h"
#include "asterfort/carces.h"
#include "asterfort/celces.h"
#include "asterfort/cesexi.h"
#include "asterfort/coqrep.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/dxqpgl.h"
#include "asterfort/dxtpgl.h"
#include "asterfort/elrfvf.h"
#include "asterfort/exlim1.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/jexnum.h"
#include "asterfort/mecact.h"
#include "asterfort/megeom.h"
#include "asterfort/merime.h"
#include "asterfort/mrmult.h"
#include "asterfort/mtdscr.h"
#include "asterfort/rcmfmc.h"
#include "asterfort/setStructFields.h"
#include "asterfort/utmess.h"
#include "asterfort/vtcrem.h"
!
    public :: effect_t, eff_read, eff_efge, eff_cut, eff_value
!
! - Q = sum coef * EFGE_ELNO(cell, node, cmp)
    type effect_t
        integer(kind=8) :: n = 0
        integer(kind=8), allocatable :: cell(:), node(:)
        character(len=8), allocatable :: cmp(:)
        real(kind=8), allocatable :: coef(:)
    end type effect_t
!
contains
!
! - Terms of the effect iocc of the keyword EFFET (EFGE, SIGM, POINT_CHAUD)
!
    subroutine eff_read(iocc, mesh, cara, eff)
        integer(kind=8), intent(in) :: iocc
        character(len=8), intent(in) :: mesh, cara
        type(effect_t), intent(inout) :: eff
        integer(kind=8), parameter :: mxpt = 10
        integer(kind=8) :: nbret, ino, nc, i, k, nn, np, ip, nhit
        integer(kind=8), pointer :: cells(:) => null(), conn(:) => null()
        integer(kind=8), allocatable :: hit(:), loc(:)
        character(len=16) :: nomch, cmp, name, scheme
        character(len=8) :: face
        character(len=24) :: grma, grno
        real(kind=8) :: ori(3), dir(3), dist(mxpt), w(mxpt), xp(3), thick, ff(9), rot(2)
        real(kind=8), pointer :: coor(:) => null()
        aster_logical :: inside
!
        call eff_clean(eff)
        call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
        call getvtx('EFFET', 'NOM', iocc=iocc, scal=name, nbret=nbret)
        call getvtx('EFFET', 'NOM_CHAM', iocc=iocc, scal=nomch, nbret=nbret)
        call getvtx('EFFET', 'GROUP_MA', iocc=iocc, scal=grma, nbret=nbret)
        call group(mesh//'.GROUPEMA', grma, name, cells)
        nc = size(cells)
        face = 'MOY'
        if (nomch .ne. 'EFGE') call getvtx('EFFET', 'NIVE_COUCHE', iocc=iocc, scal=face, &
                                           nbret=nbret)
!
        if (nomch .ne. 'POINT_CHAUD') then
! --------- one node, mean over the cells of the group that hold it
            call getvtx('EFFET', 'NOM_CMP', iocc=iocc, scal=cmp, nbret=nbret)
            call getvtx('EFFET', 'GROUP_NO', iocc=iocc, scal=grno, nbret=nbret)
            call group(mesh//'.GROUPENO', grno, name, conn)
            if (size(conn) .ne. 1) call utmess('F', 'LIGNEINFL_10', nk=2, &
                                               valk=[grno, name//'        '])
            ino = conn(1)
            allocate (hit(nc), loc(nc))
            nhit = 0
            do i = 1, nc
                call jeveuo(jexnum(mesh//'.CONNEX', cells(i)), 'L', vi=conn)
                call jelira(jexnum(mesh//'.CONNEX', cells(i)), 'LONMAX', nn)
                do k = 1, nn
                    if (conn(k) .ne. ino) cycle
                    nhit = nhit+1
                    hit(nhit) = cells(i)
                    loc(nhit) = k
                    exit
                end do
            end do
            if (nhit .eq. 0) call utmess('F', 'LIGNEINFL_15', nk=2, valk=[grno, grma])
            do i = 1, nhit
                if (nomch .eq. 'EFGE') then
                    call add_term(eff, hit(i), loc(i), cmp(1:8), 1.d0/nhit)
                else
                    call add_stress(eff, cara, hit(i), loc(i), cmp, face, 1.d0/nhit)
                end if
            end do
            deallocate (hit, loc)
            return
        end if
!
! ----- structural stress at a weld toe
        call getvr8('EFFET', 'ORIGINE', iocc=iocc, nbval=3, vect=ori, nbret=nbret)
        call getvr8('EFFET', 'DIRECTION', iocc=iocc, nbval=3, vect=dir, nbret=nbret)
        if (sqrt(sum(dir**2)) .le. 0.d0) call utmess('F', 'LIGNEINFL_1')
        dir = dir/sqrt(sum(dir**2))
        call getvr8('EFFET', 'DISTANCE', iocc=iocc, nbval=mxpt, vect=dist, nbret=np)
        if (np .le. 0) then
            thick = 0.d0
            do i = 1, nc
                call locate(mesh, coor, cells(i), ori, inside, nn, ff)
                if (inside) thick = max(thick, shell_data(cara, cells(i), 'EP'))
            end do
            if (thick .le. 0.d0) call utmess('F', 'LIGNEINFL_16', sk=name, nr=3, valr=ori)
            scheme = 'FIN'
            call getvtx('EFFET', 'EXTRAPOLATION', iocc=iocc, scal=scheme, nbret=nbret)
            np = 2
            if (scheme .eq. 'FIN') then
                dist(1:2) = [0.4d0, 1.0d0]*thick
            else if (scheme .eq. 'QUADRATIQUE') then
                np = 3
                dist(1:3) = [0.4d0, 0.9d0, 1.4d0]*thick
            else
                dist(1:2) = [0.5d0, 1.5d0]*thick
            end if
        end if
! ----- Lagrange polynomials of the read-out points at the toe
        do ip = 1, np
            w(ip) = 1.d0
            do k = 1, np
                if (k .eq. ip) cycle
                if (abs(dist(k)-dist(ip)) .le. 1.d-12*abs(dist(k))) call utmess('F', &
                                                                                'LIGNEINFL_17', &
                                                                                sk=name)
                w(ip) = w(ip)*dist(k)/(dist(k)-dist(ip))
            end do
        end do
        allocate (hit(nc))
        do ip = 1, np
            xp = ori+dist(ip)*dir
            nhit = 0
            do i = 1, nc
                if (.not. in_plane(mesh, coor, cells(i), dir)) cycle
                call locate(mesh, coor, cells(i), xp, inside, nn, ff)
                if (.not. inside) cycle
                nhit = nhit+1
                hit(nhit) = cells(i)
            end do
            if (nhit .eq. 0) call utmess('F', 'LIGNEINFL_16', sk=name, nr=3, valr=xp)
            do i = 1, nhit
                call locate(mesh, coor, hit(i), xp, inside, nn, ff)
                call frame_angle(mesh, coor, cara, hit(i), dir, rot)
                do k = 1, nn
                    call add_stress(eff, cara, hit(i), k, 'SIXX', face, &
                                    w(ip)*ff(k)*rot(1)**2/nhit)
                    call add_stress(eff, cara, hit(i), k, 'SIYY', face, &
                                    w(ip)*ff(k)*rot(2)**2/nhit)
                    call add_stress(eff, cara, hit(i), k, 'SIXY', face, &
                                    w(ip)*ff(k)*2.d0*rot(1)*rot(2)/nhit)
                end do
            end do
        end do
        deallocate (hit)
    end subroutine eff_read
!
! - Stress component at a face as generalized forces of the shell
!
    subroutine add_stress(eff, cara, cell, node, cmp, face, coef)
        type(effect_t), intent(inout) :: eff
        character(len=8), intent(in) :: cara, face
        character(len=*), intent(in) :: cmp
        integer(kind=8), intent(in) :: cell, node
        real(kind=8), intent(in) :: coef
        real(kind=8) :: t, e, z
        character(len=2) :: ax
        t = shell_data(cara, cell, 'EP')
        e = shell_data(cara, cell, 'EXCENT')
        if (t .le. 0.d0) call utmess('F', 'LIGNEINFL_18', sk=int_to_char8(cell))
        z = 0.d0
        if (face .eq. 'SUP') z = 0.5d0*t
        if (face .eq. 'INF') z = -0.5d0*t
        ax = cmp(3:4)
        call add_term(eff, cell, node, 'N'//ax//'     ', coef*(1.d0/t-12.d0*e*z/t**3))
        if (z .ne. 0.d0) call add_term(eff, cell, node, 'M'//ax//'     ', coef*12.d0*z/t**3)
    end subroutine add_stress
!
    subroutine add_term(eff, cell, node, cmp, coef)
        type(effect_t), intent(inout) :: eff
        integer(kind=8), intent(in) :: cell, node
        character(len=8), intent(in) :: cmp
        real(kind=8), intent(in) :: coef
        type(effect_t) :: tmp
        integer(kind=8) :: n
        if (.not. allocated(eff%cell)) then
            allocate (eff%cell(64), eff%node(64), eff%cmp(64), eff%coef(64))
        else if (eff%n .eq. size(eff%cell)) then
            n = eff%n
            allocate (tmp%cell(2*n), tmp%node(2*n), tmp%cmp(2*n), tmp%coef(2*n))
            tmp%cell(1:n) = eff%cell
            tmp%node(1:n) = eff%node
            tmp%cmp(1:n) = eff%cmp
            tmp%coef(1:n) = eff%coef
            call move_alloc(tmp%cell, eff%cell)
            call move_alloc(tmp%node, eff%node)
            call move_alloc(tmp%cmp, eff%cmp)
            call move_alloc(tmp%coef, eff%coef)
        end if
        eff%n = eff%n+1
        eff%cell(eff%n) = cell
        eff%node(eff%n) = node
        eff%cmp(eff%n) = cmp
        eff%coef(eff%n) = coef
    end subroutine add_term
!
    subroutine eff_clean(eff)
        type(effect_t), intent(inout) :: eff
        eff%n = 0
        if (allocated(eff%cell)) deallocate (eff%cell, eff%node, eff%cmp, eff%coef)
    end subroutine eff_clean
!
! - Value of an effect on a field EFGE_ELNO turned into a CHAM_ELEM_S
!
    function eff_value(eff, ces, name) result(q)
        type(effect_t), intent(in) :: eff
        character(len=19), intent(in) :: ces
        character(len=16), intent(in) :: name
        real(kind=8) :: q
        integer(kind=8) :: i
        q = 0.d0
        do i = 1, eff%n
            q = q+eff%coef(i)*ces_value(ces, eff%cell(i), eff%node(i), eff%cmp(i), name)
        end do
    end function eff_value
!
    function ces_value(ces, cell, node, cmp, name) result(v)
        character(len=19), intent(in) :: ces
        integer(kind=8), intent(in) :: cell, node
        character(len=8), intent(in) :: cmp
        character(len=16), intent(in) :: name
        real(kind=8) :: v
        integer(kind=8) :: jcesd, jcesl, icmp, iad, k
        character(len=8), pointer :: cesc(:) => null()
        real(kind=8), pointer :: cesv(:) => null()
        call jeveuo(ces//'.CESD', 'L', jcesd)
        call jeveuo(ces//'.CESL', 'L', jcesl)
        call jeveuo(ces//'.CESC', 'L', vk8=cesc)
        call jeveuo(ces//'.CESV', 'L', vr=cesv)
        icmp = 0
        do k = 1, size(cesc)
            if (cesc(k) .eq. cmp) icmp = k
        end do
        iad = 0
        if (icmp .ne. 0) call cesexi('C', jcesd, jcesl, cell, node, 1_8, icmp, iad)
        if (iad .le. 0) call utmess('F', 'LIGNEINFL_19', nk=3, &
                                    valk=[character(len=24) :: cmp, int_to_char8(cell), name])
        v = cesv(iad)
    end function ces_value
!
! - Conjugate loads g of the effects (columns of sol, equations of nume):
!   generalized forces of the cells under unit displacements of their nodes.
!   Cells that share no node are computed together (colours).
!
    subroutine eff_efge(neff, eff, names, model, chmat, cara, raide, nume, neq, sol)
        integer(kind=8), intent(in) :: neff, neq
        type(effect_t), intent(in) :: eff(neff)
        character(len=16), intent(in) :: names(neff)
        character(len=8), intent(in) :: model, chmat, cara
        character(len=19), intent(in) :: raide
        character(len=14), intent(in) :: nume
        real(kind=8), intent(inout) :: sol(neq, neff)
!
        character(len=19), parameter :: disp = '&&SHEFF.DISP', ligr = '&&SHEFF.LIGREL'
        character(len=19), parameter :: ces0 = '&&SHEFF.CES0', ces1 = '&&SHEFF.CES1'
        character(len=8) :: mesh
        integer(kind=8) :: nbma, nbno, ie, i, k, ncel, col, ncol, nn, idof, mxd, ieq, no
        integer(kind=8), allocatable :: mark(:), list(:), colour(:), used(:), nst(:), leq(:)
        integer(kind=8), allocatable :: sub(:), dofs(:, :), nd(:)
        integer(kind=8), pointer :: deeq(:) => null(), conn(:) => null()
        real(kind=8), pointer :: vale(:) => null()
        real(kind=8) :: dq
!
        call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
        call dismoi('NB_MA_MAILLA', mesh, 'MAILLAGE', repi=nbma)
        call dismoi('NB_NO_MAILLA', mesh, 'MAILLAGE', repi=nbno)
        allocate (mark(nbma))
        mark = 0
        ncel = 0
        do ie = 1, neff
            do i = 1, eff(ie)%n
                if (mark(eff(ie)%cell(i)) .eq. 0) then
                    ncel = ncel+1
                    mark(eff(ie)%cell(i)) = ncel
                end if
            end do
        end do
        if (ncel .eq. 0) return
        allocate (list(ncel), colour(ncel), used(nbno), sub(ncel), nd(ncel))
        do i = 1, nbma
            if (mark(i) .ne. 0) list(mark(i)) = i
        end do
! ----- equations of the nodes
        call jeveuo(nume//'.NUME.DEEQ', 'L', vi=deeq)
        allocate (nst(nbno+1), leq(neq))
        nst = 0
        do ieq = 1, neq
            no = deeq(2*ieq-1)
            if (no .gt. 0 .and. deeq(2*ieq) .gt. 0) nst(no+1) = nst(no+1)+1
        end do
        do no = 1, nbno
            nst(no+1) = nst(no+1)+nst(no)
        end do
        used = 0
        do ieq = 1, neq
            no = deeq(2*ieq-1)
            if (no .le. 0 .or. deeq(2*ieq) .le. 0) cycle
            used(no) = used(no)+1
            leq(nst(no)+used(no)) = ieq
        end do
! ----- equations of the cells
        mxd = 0
        do k = 1, 2
            if (k .eq. 2) then
                allocate (dofs(mxd, ncel))
                dofs = 0
            end if
            do i = 1, ncel
                call jeveuo(jexnum(mesh//'.CONNEX', list(i)), 'L', vi=conn)
                call jelira(jexnum(mesh//'.CONNEX', list(i)), 'LONMAX', nn)
                nd(i) = 0
                do idof = 1, nn
                    no = conn(idof)
                    do ieq = nst(no)+1, nst(no+1)
                        nd(i) = nd(i)+1
                        if (k .eq. 2) dofs(nd(i), i) = leq(ieq)
                    end do
                end do
                mxd = max(mxd, nd(i))
            end do
        end do
! ----- greedy colouring
        colour = 0
        ncol = 0
        do while (any(colour .eq. 0))
            ncol = ncol+1
            used = 0
            do i = 1, ncel
                if (colour(i) .ne. 0) cycle
                call jeveuo(jexnum(mesh//'.CONNEX', list(i)), 'L', vi=conn)
                call jelira(jexnum(mesh//'.CONNEX', list(i)), 'LONMAX', nn)
                if (any(used(conn(1:nn)) .ne. 0)) cycle
                used(conn(1:nn)) = 1
                colour(i) = ncol
            end do
        end do
!
        call vtcrem(disp, raide, 'V', 'R')
        call jeveuo(disp//'.VALE', 'E', vr=vale)
        do col = 1, ncol
            nn = 0
            do i = 1, ncel
                if (colour(i) .ne. col) cycle
                nn = nn+1
                sub(nn) = list(i)
            end do
            call detrsd('LIGREL', ligr)
            call exlim1(sub, nn, model, 'V', ligr)
            vale = 0.d0
            call cell_efge(model, chmat, cara, ligr, disp, ces0)
            do idof = 1, mxd
                vale = 0.d0
                do i = 1, ncel
                    if (colour(i) .eq. col .and. idof .le. nd(i)) vale(dofs(idof, i)) = 1.d0
                end do
                call cell_efge(model, chmat, cara, ligr, disp, ces1)
                do ie = 1, neff
                    do k = 1, eff(ie)%n
                        i = mark(eff(ie)%cell(k))
                        if (colour(i) .ne. col .or. idof .gt. nd(i)) cycle
                        dq = ces_value(ces1, list(i), eff(ie)%node(k), eff(ie)%cmp(k), &
                                       names(ie))- &
                             ces_value(ces0, list(i), eff(ie)%node(k), eff(ie)%cmp(k), &
                                       names(ie))
                        sol(dofs(idof, i), ie) = sol(dofs(idof, i), ie)+eff(ie)%coef(k)*dq
                    end do
                end do
            end do
        end do
        call detrsd('LIGREL', ligr)
        call detrsd('CHAMP_GD', disp)
        call detrsd('CHAM_ELEM_S', ces0)
        call detrsd('CHAM_ELEM_S', ces1)
        deallocate (mark, list, colour, used, sub, nd, nst, leq, dofs)
    end subroutine eff_efge
!
! - EFGE_ELNO of the cells of ligr under the displacements disp (linear
!   elastic, inputs set as CALC_CHAMP does from an EVOL_ELAS)
!
    subroutine cell_efge(model, chmat, cara, ligr, disp, ces)
        character(len=8), intent(in) :: model, chmat, cara
        character(len=19), intent(in) :: ligr, disp, ces
        integer(kind=8), parameter :: nbinmx = 60
        character(len=8) :: lpain(nbinmx), lpaout(1), mesh
        character(len=19) :: lchin(nbinmx), lchout(1)
        character(len=19), parameter :: chnlin = '&&SHEFF.NONLIN', chtime = '&&SHEFF.INST'
        character(len=19), parameter :: chout = '&&SHEFF.EFGE'
        character(len=24) :: chgeom, mateco
        integer(kind=8) :: nbin
!
        call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
        call megeom(model, chgeom)
        call rcmfmc(chmat, mateco, l_ther_=ASTER_FALSE)
        call mecact('V', chnlin, 'MAILLA', mesh, 'NEUT_I', ncmp=1_8, nomcmp='X1', si=0_8)
        call mecact('V', chtime, 'MAILLA', mesh, 'INST_R', ncmp=1_8, nomcmp='INST', sr=0.d0)
        lpain = ' '
        lchin = ' '
        lpain(1) = 'PGEOMER'
        lchin(1) = chgeom(1:19)
        lpain(2) = 'PMATERC'
        lchin(2) = mateco(1:19)
        lpain(3) = 'PDEPLAR'
        lchin(3) = disp
        lpain(4) = 'PNONLIN'
        lchin(4) = chnlin
        lpain(5) = 'PINSTR'
        lchin(5) = chtime
        lpain(6) = 'PCOMPOR'
        lchin(6) = chmat//'.COMPOR'
        lpain(7) = 'PCACOQU'
        lchin(7) = cara//'.CARCOQUE'
        lpain(8) = 'PCAORIE'
        lchin(8) = cara//'.CARORIEN'
        nbin = 8
        call setStructFields(cara, nbinmx, lchin, lpain, nbin)
        lpaout(1) = 'PEFFORR'
        lchout(1) = chout
        call detrsd('CHAMP_GD', chout)
        call calcul('S', 'EFGE_ELNO', ligr, nbin, lchin, lpain, 1_8, lchout, lpaout, 'V', 'OUI')
        call detrsd('CHAM_ELEM_S', ces)
        call celces(chout, 'V', ces)
        call detrsd('CHAMP_GD', chout)
    end subroutine cell_efge
!
! - Conjugate load of the resultant of a cut: g = K_g.v
!
    subroutine eff_cut(iocc, name, mesh, model, chmat, cara, nume, neq, g)
        integer(kind=8), intent(in) :: iocc, neq
        character(len=16), intent(in) :: name
        character(len=8), intent(in) :: mesh, model, chmat, cara
        character(len=14), intent(in) :: nume
        real(kind=8), intent(out) :: g(neq)
!
        character(len=19), parameter :: ligr = '&&SHEFF.LIGREL', matel = '&&SHEFF.MATEL'
        character(len=19), parameter :: matas = '&&SHEFF.MATAS'
        integer(kind=8), parameter :: ncut = 6
        character(len=8), parameter :: cmps(ncut) = (/'N       ', 'VY      ', 'VZ      ', &
                                                      'MT      ', 'MFY     ', 'MFZ     '/)
        character(len=24), pointer :: loads(:) => null()
        character(len=19) :: lmatel(1)
        character(len=24) :: grma, grno, mateco
        character(len=16) :: cmp
        character(len=24) :: ligrmo
        real(kind=8) :: pt(3), ax(3, 3), axis(3), r(3), v(6)
        real(kind=8), pointer :: coor(:) => null()
        real(kind=8), allocatable :: vr(:)
        integer(kind=8) :: nbret, nbno, nbma, i, k, nn, nsub, ieq, no, ic, kc, lmat, nother
        integer(kind=8), pointer :: cells(:) => null(), nodes(:) => null(), conn(:) => null()
        integer(kind=8), pointer :: deeq(:) => null(), repe(:) => null()
        integer(kind=8), allocatable :: sub(:), side(:)
        aster_logical, allocatable :: cut(:)
!
        call getvtx('EFFET', 'NOM_CMP', iocc=iocc, scal=cmp, nbret=nbret)
        call getvtx('EFFET', 'GROUP_MA', iocc=iocc, scal=grma, nbret=nbret)
        call getvtx('EFFET', 'GROUP_NO', iocc=iocc, scal=grno, nbret=nbret)
        call getvr8('EFFET', 'POINT', iocc=iocc, nbval=3, vect=pt, nbret=nbret)
        call getvr8('EFFET', 'AXE_X', iocc=iocc, nbval=3, vect=ax(:, 1), nbret=nbret)
        call getvr8('EFFET', 'AXE_Y', iocc=iocc, nbval=3, vect=ax(:, 2), nbret=nbret)
        r = cross(ax(:, 1), ax(:, 2))
        if (sqrt(sum(r**2)) .le. 1.d-10*sqrt(sum(ax(:, 1)**2)*sum(ax(:, 2)**2))) then
            call utmess('F', 'LIGNEINFL_20', sk=name)
        end if
        ax(:, 1) = ax(:, 1)/sqrt(sum(ax(:, 1)**2))
        ax(:, 3) = r/sqrt(sum(r**2))
        ax(:, 2) = cross(ax(:, 3), ax(:, 1))
        ic = 0
        do k = 1, ncut
            if (cmp .eq. cmps(k)) ic = k
        end do
        kc = ic
        if (ic .gt. 3) kc = ic-3
        axis = ax(:, kc)
!
        call dismoi('NB_NO_MAILLA', mesh, 'MAILLAGE', repi=nbno)
        call dismoi('NB_MA_MAILLA', mesh, 'MAILLAGE', repi=nbma)
        call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
        call dismoi('NOM_LIGREL', model, 'MODELE', repk=ligrmo)
        call jeveuo(ligrmo(1:19)//'.REPE', 'L', vi=repe)
        allocate (cut(nbno), side(nbma))
        cut = ASTER_FALSE
        side = 0
        call group(mesh//'.GROUPENO', grno, name, nodes)
        cut(nodes) = ASTER_TRUE
        call group(mesh//'.GROUPEMA', grma, name, cells)
        side(cells) = 1
! ----- cells of the group on the cut; some cells must be on the other side
        allocate (sub(size(cells)))
        nsub = 0
        nother = 0
        do i = 1, nbma
            if (repe(2*i-1) .eq. 0) cycle
            call jeveuo(jexnum(mesh//'.CONNEX', i), 'L', vi=conn)
            call jelira(jexnum(mesh//'.CONNEX', i), 'LONMAX', nn)
            if (.not. any(cut(conn(1:nn)))) cycle
            if (side(i) .eq. 1) then
                nsub = nsub+1
                sub(nsub) = i
            else
                nother = nother+1
            end if
        end do
        if (nsub .eq. 0 .or. nother .eq. 0) call utmess('F', 'LIGNEINFL_21', nk=3, &
                                                        valk=[character(len=24) :: name, grma, &
                                                              grno])
! ----- stiffness of these cells on the numbering of the structure
        call exlim1(sub, nsub, model, 'V', ligr)
        call rcmfmc(chmat, mateco, l_ther_=ASTER_FALSE)
        call merime(model, 0_8, loads, chmat, mateco, cara, 0.d0, ' ', matel, 0_8, 'V', ligr)
        lmatel(1) = matel
        call asmatr(1_8, lmatel, ' ', nume, ' ', 'ZERO', 'V', 1_8, matas)
        call mtdscr(matas)
        call jeveuo(matas//'.&INT', 'L', lmat)
! ----- rigid displacement of the cut nodes conjugate to the component
        allocate (vr(neq))
        vr = 0.d0
        call jeveuo(nume//'.NUME.DEEQ', 'L', vi=deeq)
        do ieq = 1, neq
            no = deeq(2*ieq-1)
            k = deeq(2*ieq)
            if (no .le. 0 .or. k .le. 0 .or. k .gt. 6) cycle
            if (.not. cut(no)) cycle
            v = 0.d0
            if (ic .le. 3) then
                v(1:3) = axis
            else
                v(1:3) = cross(axis, coor(3*no-2:3*no)-pt)
                v(4:6) = axis
            end if
            vr(ieq) = v(k)
        end do
        call mrmult('ZERO', lmat, vr, g, 1_8, ASTER_TRUE)
        do ieq = 1, neq
            if (deeq(2*ieq) .le. 0) g(ieq) = 0.d0
        end do
        call detrsd('MATR_ASSE', matas)
        call detrsd('MATR_ELEM', matel)
        call detrsd('LIGREL', ligr)
        deallocate (cut, side, sub, vr)
    end subroutine eff_cut
!
    function cross(a, b) result(c)
        real(kind=8), intent(in) :: a(3), b(3)
        real(kind=8) :: c(3)
        c = [a(2)*b(3)-a(3)*b(2), a(3)*b(1)-a(1)*b(3), a(1)*b(2)-a(2)*b(1)]
    end function cross
!
! - Entities of a group of the mesh
!
    subroutine group(coll, grp, name, list)
        character(len=*), intent(in) :: coll
        character(len=24), intent(in) :: grp
        character(len=16), intent(in) :: name
        integer(kind=8), pointer, intent(out) :: list(:)
        integer(kind=8) :: iret, n
        call jeexin(jexnom(coll, grp), iret)
        n = 0
        if (iret .ne. 0) call jelira(jexnom(coll, grp), 'LONUTI', n)
        if (n .eq. 0) call utmess('F', 'LIGNEINFL_22', nk=2, valk=[character(len=24) :: grp, name])
        call jeveuo(jexnom(coll, grp), 'L', vi=list)
        list => list(1:n)
    end subroutine group
!
! - Shell characteristic of a cell (field CARCOQUE of the CARA_ELEM), 0 if
!   the cell has none
!
    function shell_data(cara, cell, cmp) result(v)
        character(len=8), intent(in) :: cara
        integer(kind=8), intent(in) :: cell
        character(len=*), intent(in) :: cmp
        real(kind=8) :: v
        character(len=19), parameter :: ces = '&&SHEFF.CARCOQ'
        integer(kind=8) :: iret, jcesd, jcesl, k, icmp, iad
        character(len=8), pointer :: cesc(:) => null(), cesk(:) => null()
        character(len=8), save :: last = ' '
        real(kind=8), pointer :: cesv(:) => null()
        v = 0.d0
        call jeexin(cara//'.CARCOQUE  .VALE', iret)
        if (iret .eq. 0) return
        call jeexin(ces//'.CESK', iret)
        if (iret .eq. 0 .or. last .ne. cara) then
            call detrsd('CHAM_ELEM_S', ces)
            call carces(cara//'.CARCOQUE', 'ELEM', ' ', 'V', ces, 'A', iret)
            last = cara
        end if
        call jeveuo(ces//'.CESK', 'L', vk8=cesk)
        call jeveuo(ces//'.CESD', 'L', jcesd)
        call jeveuo(ces//'.CESL', 'L', jcesl)
        call jeveuo(ces//'.CESC', 'L', vk8=cesc)
        call jeveuo(ces//'.CESV', 'L', vr=cesv)
        icmp = 0
        do k = 1, size(cesc)
            if (cesc(k) .eq. cmp) icmp = k
        end do
        if (icmp .eq. 0) return
        call cesexi('C', jcesd, jcesl, cell, 1_8, 1_8, icmp, iad)
        if (iad .gt. 0) v = cesv(iad)
    end function shell_data
!
! - Intrinsic frame of a shell cell from its corners (rows: axes)
!
    subroutine cell_frame(mesh, coor, cell, nn, ncor, xyz, pgl)
        character(len=8), intent(in) :: mesh
        real(kind=8), intent(in) :: coor(*)
        integer(kind=8), intent(in) :: cell
        integer(kind=8), intent(out) :: nn, ncor
        real(kind=8), intent(out) :: xyz(3, 9), pgl(3, 3)
        integer(kind=8), pointer :: conn(:) => null()
        integer(kind=8) :: k
        call jeveuo(jexnum(mesh//'.CONNEX', cell), 'L', vi=conn)
        call jelira(jexnum(mesh//'.CONNEX', cell), 'LONMAX', nn)
        ncor = 0
        if (nn .eq. 3 .or. nn .eq. 6 .or. nn .eq. 7) ncor = 3
        if (nn .eq. 4 .or. nn .eq. 8 .or. nn .eq. 9) ncor = 4
        pgl = 0.d0
        xyz = 0.d0
        if (ncor .eq. 0) return
        do k = 1, nn
            xyz(:, k) = coor(3*conn(k)-2:3*conn(k))
        end do
        if (ncor .eq. 3) call dxtpgl(xyz, pgl)
        if (ncor .eq. 4) call dxqpgl(xyz, pgl)
    end subroutine cell_frame
!
! - Is the direction dir in the plane of the cell?
!
    function in_plane(mesh, coor, cell, dir) result(ok)
        character(len=8), intent(in) :: mesh
        real(kind=8), intent(in) :: coor(*), dir(3)
        integer(kind=8), intent(in) :: cell
        aster_logical :: ok
        real(kind=8) :: xyz(3, 9), pgl(3, 3)
        integer(kind=8) :: nn, ncor
        call cell_frame(mesh, coor, cell, nn, ncor, xyz, pgl)
        ok = ncor .gt. 0
        if (ok) ok = abs(dot_product(pgl(3, :), dir)) .le. 1.d-3
    end function in_plane
!
! - Shape functions of a cell at a point, when the point is in the cell:
!   straight edges, inverse mapping by the corners (Newton, exact in one
!   step for a triangle or a parallelogram)
!
    subroutine locate(mesh, coor, cell, x, inside, nn, ff)
        character(len=8), intent(in) :: mesh
        real(kind=8), intent(in) :: coor(*), x(3)
        integer(kind=8), intent(in) :: cell
        aster_logical, intent(out) :: inside
        integer(kind=8), intent(out) :: nn
        real(kind=8), intent(out) :: ff(9)
        real(kind=8) :: xyz(3, 9), pgl(3, 3), xy(2, 4), p(3), size0, xi(2), s(4), ds(4, 2)
        real(kind=8) :: jac(2, 2), res(2), det, dxi(2)
        integer(kind=8) :: ncor, k, it
        real(kind=8), parameter :: tol = 1.d-6
        character(len=8) :: elrefe
!
        inside = ASTER_FALSE
        ff = 0.d0
        call cell_frame(mesh, coor, cell, nn, ncor, xyz, pgl)
        if (ncor .eq. 0) return
        do k = 1, ncor
            xy(:, k) = matmul(pgl(1:2, :), xyz(:, k)-xyz(:, 1))
        end do
        size0 = maxval(abs(xy(:, 1:ncor)))
        p = matmul(pgl, x-xyz(:, 1))
        if (abs(p(3)) .gt. 1.d-4*size0) return
        xi = 0.d0
        if (ncor .eq. 3) xi = 1.d0/3.d0
        do it = 1, 30
            if (ncor .eq. 3) then
                s(1:3) = [1.d0-xi(1)-xi(2), xi(1), xi(2)]
                ds(1:3, 1) = [-1.d0, 1.d0, 0.d0]
                ds(1:3, 2) = [-1.d0, 0.d0, 1.d0]
            else
                s = 0.25d0*[(1.d0-xi(1))*(1.d0-xi(2)), (1.d0+xi(1))*(1.d0-xi(2)), &
                            (1.d0+xi(1))*(1.d0+xi(2)), (1.d0-xi(1))*(1.d0+xi(2))]
                ds(:, 1) = 0.25d0*[-(1.d0-xi(2)), 1.d0-xi(2), 1.d0+xi(2), -(1.d0+xi(2))]
                ds(:, 2) = 0.25d0*[-(1.d0-xi(1)), -(1.d0+xi(1)), 1.d0+xi(1), 1.d0-xi(1)]
            end if
            res = p(1:2)-matmul(xy(:, 1:ncor), s(1:ncor))
            if (maxval(abs(res)) .le. 1.d-12*size0) exit
            jac = matmul(xy(:, 1:ncor), ds(1:ncor, :))
            det = jac(1, 1)*jac(2, 2)-jac(1, 2)*jac(2, 1)
            if (abs(det) .le. 1.d-14*size0**2) return
            dxi = [jac(2, 2)*res(1)-jac(1, 2)*res(2), jac(1, 1)*res(2)-jac(2, 1)*res(1)]/det
            xi = xi+dxi
            if (maxval(abs(xi)) .gt. 1.d2) return
        end do
        if (ncor .eq. 3) then
            if (min(xi(1), xi(2), 1.d0-xi(1)-xi(2)) .lt. -tol) return
        else
            if (maxval(abs(xi)) .gt. 1.d0+tol) return
        end if
        inside = ASTER_TRUE
        select case (nn)
        case (3)
            elrefe = 'TR3'
        case (4)
            elrefe = 'QU4'
        case (6)
            elrefe = 'TR6'
        case (7)
            elrefe = 'TR7'
        case (8)
            elrefe = 'QU8'
        case default
            elrefe = 'QU9'
        end select
        call elrfvf(elrefe, xi, ff)
    end subroutine locate
!
! - Cosine and sine of the angle from the user frame of the shell
!   (ANGL_REP or VECTEUR of AFFE_CARA_ELEM) to the direction dir
!
    subroutine frame_angle(mesh, coor, cara, cell, dir, rot)
        character(len=8), intent(in) :: mesh, cara
        real(kind=8), intent(in) :: coor(*), dir(3)
        integer(kind=8), intent(in) :: cell
        real(kind=8), intent(out) :: rot(2)
        real(kind=8) :: xyz(3, 9), pgl(3, 3), c, s, d(2)
        integer(kind=8) :: nn, ncor
        call cell_frame(mesh, coor, cell, nn, ncor, xyz, pgl)
        call coqrep(pgl, r8dgrd()*shell_data(cara, cell, 'ALPHA'), &
                    r8dgrd()*shell_data(cara, cell, 'BETA'), c_=c, s_=s)
        d = matmul(pgl(1:2, :), dir)
        d = d/sqrt(sum(d**2))
        rot(1) = c*d(1)+s*d(2)
        rot(2) = -s*d(1)+c*d(2)
    end subroutine frame_angle
!
end module shell_effect_module
