-- Configuracao do trabalho de guincho. ESTE ARQUIVO E O PADRAO PUBLICO: so veiculo, item e lugar que existem em
-- qualquer servidor (GTA V Enhanced + WHIP oficial). Quem baixa o pacote joga sem configurar nada.
--
--   setr d11_guincho_preset vanilla   (padrao) -> so este arquivo
--   setr d11_guincho_preset d11                -> este arquivo + shared/job_config_d11.lua por cima
--
-- Valores de dinheiro, tempo e pontos sao de TESTE: ajuste para o seu servidor.
TowJobConfig = {
    -- Guincho de plataforma do pacote (resource d11_flatbed): o flatbed do GTA V com a prancha presa a um osso
    -- que o jogo sabe mover. Cada modelo precisa de calibracao no /guinchocreator (aba Veiculos) antes da
    -- primeira puxada. Sem o d11_flatbed ligado, troque por 'flatbed' (a prancha nao abaixa) ou pelo seu guincho.
    models = {'d11_flatbed'},
    modelLabels = {'Flatbed'},
    -- Vaga de devolucao: retangulo no chao centrado no ponto 'return' do /guinchocreator, virado para o heading dele.
    -- length/width: tamanho desenhado (m). O guincho conta como dentro quando o centro dele fica ate `along` m da
    -- linha do meio no comprimento e `across` m no lado, alinhado ate `angle` graus (de frente ou de re).
    returnBay = { length = 10.5, width = 3.4, along = 2.0, across = 1.0, angle = 20.0, see = 35.0 },
    npcModels = {'sultan','blista','asea'},
    -- Item do kit de reparo (cenarios reparaveis). nil = repara sem item nenhum; o WHIP oficial nao tem kit.
    repairItem = nil,
    npcIntervalMin = 120, npcIntervalMax = 240,
    rental = 250, deposit = 500,
    -- Quem cai (ou o servidor reinicia) no meio do trabalho tem estes minutos para voltar e achar o plantao, o guincho
    -- alugado e o chamado como deixou; o guincho e o carro do chamado nascem de novo onde estavam. Vencido o prazo, o
    -- aluguel e encerrado e a caucao volta para a conta. 0 desliga: sair do jogo encerra tudo na hora.
    recoveryMinutes = 15,
    reward = 500, perKm = 0.5,
    repairReward = 500, policeReward = 1200, privateReward = 1000,
    lookupDays = 7, -- historico exibido no balcao de consulta
    feedLimit = 30, -- ocorrencias gerais no balcao
    -- Quem pede remocao como policia (em servico) e o patio: ponto de entrega 'yardLabel' + uma garagem do WHIP
    -- criada nele (yardGarage), onde o dono retira o carro.
    policeJobs = { 'police', 'bcso', 'sasp' },
    yardLabel = 'Drop-off - Impound', yardGarage = 'tow_yard', yardName = 'Tow Impound Lot',
    -- Cabo enrolado pelo whip_rope (SetRopeLength): a corda encolhe/estica aos poucos em vez de ser refeita a cada
    -- ~0,25 m. false: volta ao jeito antigo (refazer). reelSpeed: m/s do enrolar.
    reelCable = true, reelSpeed = 2.0,
    -- Aparencia do cabo e do gancho: os modelos vem no d11_cable_props (ou no d11_atm_cable, se voce ja tiver o nosso
    -- roubo de caixa eletronico; sao os mesmos tres modelos). Sem nenhum dos dois ligado, ponha os dois como nil:
    -- a corda vira a padrao do whip_rope, sem gancho na ponta, e o resto funciona igual.
    -- thickness: 1 = a grossura do cabo do caixa eletronico; menor = mais fino.
    cableLook = { model = joaat('d11_cable_seg'), modelNoShadow = joaat('d11_cable_seg_ns'), thickness = 0.6 },
    cableHook = {
        model = 'd11_cable_hook',
        -- na mao (HoldProps do whip_core, todos veem)
        hand = { bone = 28422, offset = { x = -0.06, y = 0.0, z = 0.0 }, rot = { x = 0.0, y = -90.0, z = 0.0 } },
        -- no carro, no ponto de engate: deitado, com o cabo saindo para o guincho (graus)
        rear = { x = 90.0, y = 0.0, z = 0.0 }, front = { x = 90.0, y = 0.0, z = 180.0 },
    },
}

-- Percentages are mutually exclusive: at most one bonus per completed call.
-- `loot`: itens achados no carro. So cai o que existe no servidor (GetItemDef); 'lockpick' e do WHIP oficial.
-- Titulo e descricao saem do arquivo de idioma (locales/en.lua, chave `scenario`); troque por um texto seu se
-- preferir escrever o cenario direto aqui. / Title and description come from the language file; replace the
-- TowText(...) call with your own string to write a scenario here instead.
TowJobConfig.scenarios = {
    {id='breakdown',title=TowText('scenario.breakdown.title'),description=TowText('scenario.breakdown.text'),repairable=true,engine=150,body=950,
        loot={{item='lockpick',chance=10}}},
    {id='collision',title=TowText('scenario.collision.title'),description=TowText('scenario.collision.text'),repairable=false,engine=80,body=450,
        loot={{item='lockpick',chance=6}}},
    {id='abandoned',title=TowText('scenario.abandoned.title'),description=TowText('scenario.abandoned.text'),repairable=false,engine=100,body=650,
        loot={{item='lockpick',chance=8}}},
    {id='stranded',title=TowText('scenario.stranded.title'),description=TowText('scenario.stranded.text'),repairable=false,engine=120,body=900,
        loot={{item='lockpick',chance=8}}},
    {id='suspicious',title=TowText('scenario.suspicious.title'),description=TowText('scenario.suspicious.text'),repairable=false,engine=100,body=700,
        loot={{item='lockpick',chance=5}}},
}
-- Conversao de valores (lavagem) ao concluir um chamado NPC: desligada no padrao publico, porque depende de itens de
-- dinheiro sujo que o WHIP oficial nao tem. Para ligar, aponte `items` para os seus.
TowJobConfig.laundering = {enabled=false,fee=0.20,maxValue=1000,cooldown=900,items={}}
