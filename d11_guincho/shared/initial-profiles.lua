-- Calibracoes dos guinchos ONX (d12-towtruck/initial-profiles.lua da VPS).
local profiles={["onx_tftowson"]={["bone"]=65,["lock"]={["x"]=-0.0058284450666,["y"]=0.01057945330173,["z"]=-0.05278251387817},["openPosition"]={["x"]=3.310159809e-05,["y"]=-6.05758810043335,["z"]=0.07303084433078},["cable"]={["x"]=0.00282245387383,["y"]=2.49446856449691,["z"]=-0.05300120840064},["maxWidth"]=2.1,["entry"]={["x"]=0.01810587777516,["y"]=-2.97933317186268,["z"]=-0.05253070463438},["controls"]={["bone"]=47,["offset"]={["x"]=-0.34216591518597,["y"]=-0.15114626072979,["z"]=0.26078079860441}},["boneCount"]=113,["maxLength"]=5,["openForward"]={["x"]=-2.202734261658179e-07,["y"]=0.97326585220857,["z"]=0.22968095269938},["closedPosition"]={["x"]=0.0001071531733,["y"]=-2.99162721633911,["z"]=0.54630458354949},["cableBone"]=65},["onx_tftowson2"]={["bone"]=71,["lock"]={["x"]=0.02999583006292,["y"]=0.0277303965521,["z"]=-0.05266813053657},["openPosition"]={["x"]=8.381716907e-05,["y"]=-6.93024349212646,["z"]=0.07291814684867},["cable"]={["x"]=0.01989818701788,["y"]=2.49182318080418,["z"]=-0.05285964747959},["maxWidth"]=2.1,["entry"]={["x"]=0.01369011760109,["y"]=-2.96677937319055,["z"]=-0.05234545993048},["controls"]={["bone"]=62,["offset"]={["x"]=-0.08712912341752,["y"]=1.15428111118813,["z"]=0.17996290660291}},["boneCount"]=124,["maxLength"]=5,["openForward"]={["x"]=-1.0179022580381061e-07,["y"]=0.97326065052058,["z"]=0.22970362757186},["closedPosition"]={["x"]=-0.00036128610372,["y"]=-3.86310815811157,["z"]=0.54618728160858},["cableBone"]=71}}
-- d11_flatbed (o guincho do pacote): prancha solta, pontos no quadro dela (osso -1; origem na dobradica, piso em
-- z 0.055). Medidos no modelo: piso de y -1.59 (ponta) a 5.03 (colunas da frente), bordas em x +-1.25, guincho da
-- frente em y 5.09. O painel fica na lateral do chassi (osso 0), do lado do motorista.
profiles.d11_flatbed={bone=-1,boneCount=59,cableBone=-1,
    cable={x=0.0,y=5.05,z=0.30},lock={x=0.0,y=1.72,z=0.055},entry={x=0.0,y=-1.55,z=0.055},
    controls={bone=0,offset={x=-1.15,y=0.60,z=0.15}},
    platformBounds={front={x=0.0,y=5.0,z=0.055},left={x=-1.25,y=1.72,z=0.055},right={x=1.25,y=1.72,z=0.055}},
    maxWidth=2.3,maxLength=6.3}
for name,p in pairs(profiles) do assert(TowPilot.installProfile(name,p)) end
-- O /guinchocreator grava calibracoes por cima destas (KVP no servidor); "Voltar ao padrao" reinstala daqui.
TowInitialProfiles=profiles
