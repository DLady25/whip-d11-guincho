-- Copiado de d12-towtruck/profile.lua (VPS, fix/tow-control-20261020 7cd5dbac7). Regras puras da rampa e perfis.
TowPilot = {
    bone = 50, boneCount = 103,
    cable = {x=0.01735673683364,y=2.50046155408457,z=-0.05288234223917},
    lock = {x=-0.01161049746433,y=0.06006009985369,z=-0.05270733629466},
    entry = {x=-0.00956830572563,y=-2.89814860045068,z=-0.05240037041514},
    maxDistance = 32.0,
    speed = 0.65,
    -- Conservative pilot limits; platform width has not been measured.
    maxWidth = 2.1, maxLength = 5.0, corridor = 1.0,
}
-- Default controls beside the cable outlet; client calibration overrides this.
TowPilot.controls={bone=50,offset={x=1.1,y=2.1,z=0.05}}
function TowPilot.headingError(wanted,current) return (wanted-current+180)%360-180 end
function TowPilot.hookOffset(minimum,maximum,side)
    return {x=0,y=side=='rear' and minimum.y or maximum.y,
        z=minimum.z+math.min(0.55,math.max(0.15,(maximum.z-minimum.z)*0.3))}
end
-- Puxada natural (2026-12-27, pedido do D11: "o carro vai virando e acertando ao ser puxado"). O carro vem SEMPRE
-- para frente, como um carro rebocado pela frente: o cabo leva o eixo da frente para o centro da plataforma (rodas
-- esterçadas para onde ele anda, ate steerMax), a traseira acompanha rodando, e o cabo ainda endireita o carro um
-- pouco mais que isso (`straighten`, a traseira arrasta de lado ate ~0,4 m/s, o que o jogo aceita com o carro andando).
-- Em cima da plataforma ele acerta o que faltar indo reto para a trava. Nao existe mais recuo: a regra anterior
-- (recuar e voltar em diagonal) empacava e obrigava a repetir o comando.
-- Entra: x,y = centro do carro no quadro da plataforma; turn = graus que a ponta puxada esta virada em relacao ao
-- guincho (anti-horario positivo); axle = meia distancia entre eixos; slack = folga do carro de cada lado na plataforma.
-- Sai: rumo em que o centro anda (graus, relativo ao guincho), giro (rad/s), velocidade (m/s), estercamento das rodas
-- da frente (graus) e, quando nao da para subir, o motivo (5o retorno; os outros vem nil).
-- Conferido fora do jogo em tools/guincho/tests/puxada_natural.lua (nenhuma roda sai da plataforma).
TowPilot.steerMax, TowPilot.lookNear, TowPilot.lookFar, TowPilot.straighten, TowPilot.footTurn = 35, 0.8, 3.0, 0.15, 25
TowPilot.crooked=TowText('cable.crooked')
function TowPilot.pull(x,y,turn,axle,slack,profile)
    local p=profile or TowPilot
    local rad,deg=math.rad,math.deg
    local off=x-p.lock.x
    local s,c=math.sin(rad(turn)),math.cos(rad(turn))
    local noseX,noseY=off-axle*s,y+axle*c
    local tailX,tailY=off+axle*s,y-axle*c
    local left=math.sqrt(off*off+(p.lock.y-y)^2)
    if tailY>p.entry.y or left<1.0 then
        local speed=left>=1.0 and p.speed or (left>0.15 and math.max(left*p.speed,0.4) or left*p.speed)
        return deg(math.atan(off,p.lock.y-y)),TowPilot.clamp(rad(TowPilot.headingError(0,turn))*1.5,0.30),speed,0
    end
    -- No pe da rampa as rodas tem de caber na plataforma: as da frente quando chegam, as de tras quando chegam.
    local margin=slack+0.10
    if noseY>p.entry.y-0.1 and (math.abs(noseX)>margin or math.abs(turn)>TowPilot.footTurn
        or (tailY>p.entry.y-0.1 and math.abs(tailX)>margin)) then return nil,nil,nil,nil,TowPilot.crooked end
    -- Com espaco a frente mira longe (vem suave); perto do pe da rampa mira curto (vira mais).
    local look=math.max(TowPilot.lookNear,math.min(TowPilot.lookFar,math.max(p.entry.y-0.1-noseY,0)/4))
    local want=deg(math.atan(noseX,look))
    local wheels=TowPilot.clamp(TowPilot.headingError(want,turn),TowPilot.steerMax)
    local ss,cs=math.sin(rad(wheels)),math.cos(rad(wheels))
    local rolling=p.speed*ss/(2*axle)   -- giro de um carro so rodando, sem arrastar pneu
    local yaw=rolling+TowPilot.clamp(rad(TowPilot.headingError(want,turn))*1.25-rolling,TowPilot.straighten)
    -- velocidade do centro = a do eixo da frente menos o giro em volta dele (fx para frente do carro, fl para a esquerda)
    local fx,fl=p.speed*cs,p.speed*ss-axle*yaw
    return turn+deg(math.atan(fl,fx)),yaw,math.sqrt(fx*fx+fl*fl),wheels
end
-- A mesma regra rodada de cabeca ate o fim, antes de mexer no carro: false = daqui ele chegaria torto no pe da rampa
-- (melhor avisar ja do que arrastar o carro ate la e parar).
function TowPilot.pullPlan(x,y,turn,axle,slack,profile)
    local p=profile or TowPilot
    for _=1,6000 do   -- 120 s em passos de 0,02 s
        local move,yaw,speed,_,why=TowPilot.pull(x,y,turn,axle,slack,p)
        if why then return false end
        if math.abs(x-p.lock.x)<0.30 and math.abs(y-p.lock.y)<0.35 then return true end
        x=x-math.sin(math.rad(move))*speed*0.02; y=y+math.cos(math.rad(move))*speed*0.02
        turn=turn+math.deg(yaw)*0.02
    end
    return true
end
-- Durante a puxada/descida: o guincho saiu do lugar, ou a rampa se mexeu? Compara com o comeco do comando. Olhar a
-- velocidade do guincho parava a toa: o peso do carro entrando ou saindo da plataforma balanca a suspensao, e era preciso
-- repetir o comando (em jogo, 2026-12-28). from/now = {pos = lugar do guincho, ramp = origem da rampa no guincho}.
TowPilot.truckSlack, TowPilot.rampSlack = 0.5, 0.10
function TowPilot.shifted(from,now)
    local function far(a,b,limit) return (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2>limit^2 end
    if far(from.ramp,now.ramp,TowPilot.rampSlack) then return 'ramp' end
    if far(from.pos,now.pos,TowPilot.truckSlack) then return 'truck' end
end
function TowPilot.clamp(x, limit) return math.max(-limit, math.min(limit, x)) end
function TowPilot.fits(width, length,profile) local p=profile or TowPilot; return width>0 and width<=p.maxWidth and length>0 and length<=p.maxLength end
-- All limits are measured in the platform bone frame, independent of ramp tilt.
-- The lock is the load center; use the smaller clearance on each side.
function TowPilot.measurePlatform(p)
    local b=p.platformBounds
    local function point(v)
        if type(v)~='table' then return false end
        for _,k in ipairs({'x','y','z'}) do
            local n=v[k]; if type(n)~='number' or n~=n or math.abs(n)>30 then return false end
        end
        return true
    end
    if type(b)~='table' or not point(b.front) or not point(b.left) or not point(b.right)
        or not point(p.lock) or not point(p.entry) then return nil,TowText('creator.mark_bounds') end
    local width=b.right.x-b.left.x
    local length=b.front.y-p.entry.y
    local maxWidth=2*math.min(p.lock.x-b.left.x,b.right.x-p.lock.x)-0.2
    local maxLength=2*math.min(b.front.y-p.lock.y,p.lock.y-p.entry.y)-0.2
    if width>10 or length>30 or maxWidth<0.3 or maxLength<1 then
        return nil,TowText('creator.bad_bounds')
    end
    return {width=width,length=length,maxWidth=maxWidth,maxLength=maxLength}
end
function TowPilot.lockable(x,y,z,forwardDot,profile)
    local p=profile or TowPilot
    return math.abs(x-p.lock.x)<0.30 and math.abs(y-p.lock.y)<0.35
        and math.abs(z)<0.35 and forwardDot>0.97
end
-- Rank rollback deck frames, not wheel/door animation helper bones. Samples are
-- chassis-local, so moving the whole truck cannot look like moving the ramp.
function TowPilot.detectPlatform(closed,open,bounds,preferred)
    if not closed or not open or #closed.bones~=#open.bones then return nil end
    local best,score=nil,-math.huge
    local centerY=bounds.y*0.5
    for i,a in ipairs(closed.bones) do
        local b=open.bones[i]
        local p,q=a.position,b.position
        local travel=p.y-q.y
        -- Sliding backwards, near the centerline, with deck axes facing forward
        -- and upward. Reject suspension helpers far outside the vehicle envelope.
        if travel>0.25 and p.y<0 and math.abs(p.x)<0.6
            and p.y>=bounds.y-1 and q.y>=bounds.y-6
            and p.z>-0.1 and p.z<2.5 and q.z>-1.5 and q.z<2.5
            and a.axes[2].y>0.7 and b.axes[2].y>0.5
            and a.axes[3].z>0.7 and b.axes[3].z>0.5 then
            local rank=-math.abs(p.y-centerY)-math.abs(p.z-0.5)-math.abs(p.x)*2
            if a.index==preferred then rank=rank+100 end
            if rank>score then best,score=a.index,rank end
        end
    end
    return best
end

TowProfiles={onx_towstorm=TowPilot}
-- Guinchos de prancha solta: modelo -> resource que cria e move a prancha em cada jogo (exports bed(veh) e
-- lowered(veh)). No perfil deles a plataforma e o "osso" -1 (TowBedBone, client/frame.lua) e nao ha captura de
-- rampa fechada/aberta: quem sabe se ela esta abaixada e o resource da prancha.
TowPilot.beds={d11_flatbed='d11_flatbed'}
function TowPilot.bedResource(hash)
    for name,resource in pairs(TowPilot.beds) do if joaat(name)==hash then return resource end end
end
function TowPilot.profileForHash(hash)
    for name,profile in pairs(TowProfiles) do if joaat(name)==hash then return profile,name end end
end
function TowPilot.validProfile(name,p)
    local function number(n,min,max) return type(n)=='number' and n==n and n>=min and n<=max end
    local function point(v) return type(v)=='table' and number(v.x,-30,30) and number(v.y,-30,30) and number(v.z,-30,30) end
    if type(name)~='string' or #name>60 or not name:match('^[%w_]+$') or type(p)~='table' then return false end
    if not number(p.boneCount,1,1024) or p.boneCount%1~=0 then return false end
    local bed=TowPilot.beds[name]~=nil
    local function bone(n) return (bed and n==-1) or (number(n,0,p.boneCount-1) and n%1==0) end
    if p.platformBounds~=nil and not TowPilot.measurePlatform(p) then return false end
    return bone(p.bone) and bone(p.cableBone) and point(p.cable) and point(p.lock) and point(p.entry)
        and type(p.controls)=='table' and bone(p.controls.bone) and point(p.controls.offset)
        and (p.bone==-1 or (point(p.openPosition) and point(p.closedPosition) and point(p.openForward)))
        and number(p.maxWidth,0.3,10) and number(p.maxLength,1,30)
end
function TowPilot.installProfile(name,p)
    if not TowPilot.validProfile(name,p) then return false end
    local clean={}
    for _,key in ipairs({'bone','boneCount','cableBone','cable','lock','entry','controls','openPosition','closedPosition','openForward','maxWidth','maxLength','platformBounds'}) do clean[key]=p[key] end
    local measured=TowPilot.measurePlatform(clean)
    if measured then clean.maxWidth=measured.maxWidth; clean.maxLength=measured.maxLength end
    TowProfiles[name]=setmetatable(clean,{__index=TowPilot}); return true
end
