-- Preset do servidor Distrito 11: so vale com `setr d11_guincho_preset d11` no server.cfg. Sem isso o resource fica
-- no padrao publico (shared/job_config.lua), que usa so carro, item e lugar do GTA + WHIP oficial.
-- Vai junto no pacote publico de proposito: e o exemplo de como trocar o padrao por um servidor de verdade.
if GetConvar('d11_guincho_preset', 'vanilla') ~= 'd11' then return end

local C = TowJobConfig

-- 2026-12-09: so os guinchos que nascem no Enhanced. O onx_towstorm (Sandstorm D205) e do onx-cvp-c-pack, que esta
-- em escrow e desligado no server-enhanced.cfg: era o 1o da lista (o selecionado ao abrir) e o aluguel falhava.
C.models = {'onx_tftowson','onx_tftowson2'}
C.modelLabels = {'Bison 45XD','Bison 45XD Crew'}

C.repairItem = 'd11_mecanica_repairkit'
C.rental, C.deposit = 250, 500   -- 2026-12-09 (usuario): era 500 + 200

-- G4 no WHIP: o patio (ponto de entrega do CamelTow + garagem do WHIP com esse nome, onde o dono retira o carro).
C.yardLabel, C.yardGarage, C.yardName = 'Entrega - Base', 'd11_patio_cameltow', 'Pátio CamelTow'

-- Cabo de aco e gancho: iguais aos do padrao publico, mas aqui os modelos vem do d11_atm_cable (que e quem os
-- transmite no servidor do D11; o d11_cable_props fica desligado para os dois nao brigarem pelo mesmo nome).

-- Loot do D11 (lockpicks graduados e pendrive/contratos do boosting).
local loot = {
    breakdown = {{item='lockpick',chance=10},{item='lockpick_uncommon',chance=3}},
    collision = {{item='lockpick_uncommon',chance=6},{item='lockpick_rare',chance=1}},
    abandoned = {{item='lockpick',chance=8},{item='lockpick_uncommon',chance=4},{item='boosting_pendrive',chance=0.5}},
    stranded = {{item='lockpick',chance=8},{item='lockpick_rare',chance=0.5}},
    suspicious = {{item='lockpick_uncommon',chance=5},{item='lockpick_rare',chance=2},{item='lockpick_epic',chance=0.25},
        {item='boosting_pendrive',chance=0.5},{item='boosting_contract_d',chance=1},{item='boosting_contract_c',chance=0.25}},
}
for _, s in ipairs(C.scenarios) do if loot[s.id] then s.loot = loot[s.id] end end

-- Lavagem com o dinheiro sujo do D11 (rewards.lua da base antiga).
C.laundering = {enabled=true,fee=0.20,maxValue=1000,cooldown=900,
    items={{name='d11_dirtymoney_stack',value=1000},{name='d11_dirtymoney_roll',value=100}}}
