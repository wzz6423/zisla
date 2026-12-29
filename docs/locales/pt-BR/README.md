# zisla

**Português (Brasil)** | [Idiomas da documentação](../README.md)

**zisla é um espaço de trabalho nativo do macOS que aparece quando você precisa e depois sai do caminho.** Mova o ponteiro para o centro superior da tela para abrir um lugar leve para trabalhos de IA ativos, mídia, transferência de arquivos, downloads e utilitários da área de trabalho. Telas sem recorte usam a mesma área de status simulada.

Estes recursos refletem o código-fonte atual, incluindo implementações ainda não lançadas. Consulte as notas da versão instalada para verificar a disponibilidade.

Implementação atual: **macOS 14+**. Apple Silicon é a configuração compatível; pacotes para Intel podem funcionar, mas a compatibilidade não é garantida.

[Assista ao tour completo de recursos — 2:40 · 1080p / 60 fps](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

[![Assista ao vídeo de lançamento do zisla](../../../web/public/media/zisla-launch-poster.webp)](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

Música: “Funkorama”, de Kevin MacLeod · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) · [Fonte](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100474).

## Por que ele fica no topo da tela

- **Sob demanda, sem roubar o foco.** Expanda pela borda superior, fixe quando necessário e continue na aplicação atual. “Ilhas flutuantes no modo recolhido” vem desativado e, ao ser ativado, mostra avisos temporários, cotas e progresso de downloads dos dois lados do recorte ou da câmera.
- **Um lugar para o trabalho em andamento.** Veja reprodução, tarefas de IA, downloads, temporizadores, e-mail, status do sistema e bateria sem abrir um painel completo.
- **Atividade de IA sem acesso às conversas.** zisla lê apenas eventos estruturados e metadados locais necessários para determinar o estado das tarefas. Nunca lê prompts nem o conteúdo das respostas.
- **O controle permanece local.** Módulos, histórico da área de transferência e Ações rápidas têm controles independentes; permissões são solicitadas no primeiro uso da função.

## O que ele faz

Assim como o espelho, o teleprompter fecha pelo botão × no canto superior direito. Ao fechar o espelho ou o teleprompter, o conteúdo da ferramenta desaparece gradualmente e o da ilha aparece. A superfície permanece centralizada na horizontal enquanto a largura e a altura mudam. Com Reduzir movimento ativado, o conteúdo muda imediatamente.

### Manter o trabalho da área de trabalho em movimento

| Recurso | Descrição |
| --- | --- |
| Reprodução atual | Mostra capa, título, progresso, letra e controles; Core Audio identifica a aplicação que realmente emite áudio quando faltam metadados. |
| Transferência e compartilhamento | Solte arquivos, mídia ou links na área superior para mantê-los na bandeja, mostrar no Finder ou abrir o compartilhamento do macOS. Comprima arquivos e pastas selecionados em ZIP, redimensione ou converta imagens selecionadas nas Ferramentas de imagem e devolva resultados bem-sucedidos à bandeja, ou importe imagens, vídeo e áudio à biblioteca do estúdio preservando o projeto e a linha do tempo atuais. A opção “Manter capturas guardadas editáveis” vem ativada por padrão. Escolha “Continuar editando” no cartão da captura na prateleira. A transferência pela rede local compartilha os arquivos selecionados por um link de navegador que pode ser reutilizado até expirar. Depois de fixar uma imagem, inicie outra captura e passe o ponteiro sobre a imagem fixada para ajustar a seleção à janela dela. A ocultação inteligente procura localmente o texto sensível selecionado e o cobre com desfoque ou mosaico. Ajuste a intensidade; o desfoque começa no nível médio. O mosaico substitui a área coberta por blocos sintéticos opacos, sem amostrar os pixels originais. |
| Área de transferência e notificações | Registra opcionalmente histórico local, reconhece novos links localmente e mostra mídia, atividade de IA, downloads do navegador, temporizadores, e-mail e atualizações no estado recolhido. Ações rápidas opcionais mostram após cada cópia um pequeno aviso da ilha com prévia rica e ações inteligentes: abrir, mostrar no Finder, pesquisar, traduzir, calcular e salvar. Após um download ou arquivo AirDrop recebido, o mesmo atalho abre sua pasta. Novas imagens do histórico entram na fila de reconhecimento de texto no dispositivo; pesquise o texto para encontrar a imagem original ou clique com o botão direito para reconhecer ou copiar o texto. As Ações rápidas também podem localizar palavras copiadas em Notas Rápidas e no histórico da área de transferência na ordem escolhida e copiar o resultado para você colar. |
| Colagem em sequência | Reúna textos, imagens e arquivos, inclusive cópias repetidas, e cole um item por vez na ordem em que os copiou. A colagem em sequência vem desativada. Ao encerrar a coleta e após cada colagem, a Ilha Dinâmica mostra uma prévia do próximo item e quantos ainda restam. |
| Espaço de trabalho diário | Inclui clima, calendário, lembretes, Mail.app, notas Markdown armazenadas no Notas da Apple, informações na tela bloqueada e mascotes opcionais. Veja a prévia do primeiro quadro antes de importar um mascote. Veja uma prévia dos mascotes e mantenha um fixo ou deixe o zisla sortear um da sua lista à meia-noite no horário local ou em um intervalo personalizado. Os mascotes ficam visíveis em uma grade de 6 colunas, com os importados primeiro e rolagem vertical dentro de uma área de 300 pontos de altura. Importe mascotes pelo topo dessa área e remova os importados nos próprios cartões. Quando faltam dados meteorológicos, outras fontes complementam o resultado mais completo; os dados disponíveis são mantidos se o restante não puder ser obtido. Os cartões selecionados usam a mesma superfície neutra Liquid Glass dos ajustes de aparência. A barra de rolagem interna fica visível, e as bordas superior e inferior usam os mesmos efeitos de esmaecimento e escala da página de ajustes. Na rotação aleatória, Intervalo de troca fica logo abaixo de Modo do mascote, seguido da escolha do lado. Na rotação aleatória, Selecionar Todos muda para Desmarcar Todos quando todos os pets estão selecionados. Esvaziar a seleção oculta o pet até você selecionar um novamente. |
| Itens fixados na mesa | Mantenha itens da prateleira, da área de transferência, das notas rápidas e do calendário na mesa. |

### Tornar o trabalho da IA visível

Na mesma linha do Qoder, marque “Internacional” e “China” separadamente. O título, o campo de entrada e as ações de cada credencial de site ficam na mesma linha. Durante a rolagem, as linhas expandidas diminuem um pouco na borda superior e aumentam na inferior. “Reduzir Movimento” desativa esse efeito.

zisla monitora atividade local de Codex, Claude Code, Pi, Rakazo, GitHub Copilot, Gemini, Grok, Kimi Code, Qwen Code, Qoder, ZCode, Zed Agent, Delta, Orca, TRAE, OpenCode, Harnext, WorkBuddy, WorkBuddy AI e outras fontes compatíveis. Mostra tarefas, estado, tendências de tokens, mapas de calor de contribuições e avisos laterais. Os controles de atividade e uso por provedor se aplicam somente aos agentes locais detectados. Desativar um provedor interrompe a coleta de atividade e uso; desativar o monitoramento de IA interrompe o trabalho em segundo plano. O uso do Grok Build é lido incrementalmente com sobreposição de 24 horas, e caches limitados liberam dados temporários. Os controles de cota podem ser alterados mesmo sem credenciais. O status do provedor informa se é necessário entrar ou usar uma conta conectada para cobrança. Instale o aplicativo ou a CLI antes de ativar o monitoramento. Salve os Cookies do site antes de ativar a cota correspondente. O monitoramento e a exibição de Gemini e Claude/GPT no Antigravity continuam separados. Para o Gemini App, salve o Cookie de gemini.google.com/usage de qualquer conta Google que deseja monitorar; o Gemini CLI é independente. Delta e Zed compartilham o orçamento dos modelos hospedados. Em “Zed / Delta”, salve o Cookie de dashboard.zed.dev da conta que você usa no Delta. O novo Cookie substitui o anterior e define a conta monitorada no Zed e no Delta. Com o monitoramento de cotas desativado, os Ajustes mostram o estado de login detectado. GPT e Codex usam o proxy de Ajustes → Rede quando ele está ativado. Cursor aparece como Grok Build e mantém as configurações existentes. Instale ou atualize a Antigravity CLI (agy) separadamente da Gemini CLI. Consulte a cota do agy em Antigravity. O Copilot CLI e o Qoder podem usar as sessões locais. Clique no ícone de chave para autorizar o acesso à conta ou região selecionada.

Para ferramentas sem fonte local estável, `zislactl` permite que scripts, CI e hooks informem progresso, uso e notificações, mantendo o protocolo neste Mac. Ajustes também detecta, instala, atualiza e remove CLIs comuns de IA e gerencia Skills locais. Veja fornecedores e comandos na [referência de integração CLI](mac/Docs/cli-reference.md).

Os cartões de status enviados pelo zislactl aparecem diretamente na aba Início da ilha, com uma ação rápida opcional.

### Resolver as pequenas tarefas úteis

| Área | Ferramentas incluídas |
| --- | --- |
| Downloads e documentos | Downloads de vídeo e áudio por `yt-dlp`; mesclar, dividir, girar, recortar, converter, renderizar, exportar texto, marcas d'água, números de página, criptografia, desbloqueio e edição de metadados PDF localmente. Marcas de texto ou imagem em imagens e PDFs podem ser únicas ou repetidas em toda a página, com ajustes de cor (apenas texto), posição (marca única), tamanho, opacidade, rotação e espaçamento (repetição). Os downloads mostram o progresso em porcentagem e uma animação de ondas ao concluir. |
| Foco e apresentação | Pomodoro com um alerta sonoro e notificação local ao final da sessão, manter acordado, impedir repouso por inatividade, limpeza de tela e teclado, teleprompter e espelho de câmera. O nome do temporizador vale apenas para a sessão atual e volta ao padrão quando ela termina ou é cancelada. Na ilha recolhida, o sol indica que a tela continua ligada e o notebook indica que o repouso por inatividade está bloqueado. Ativar Manter Tela Acordada desativa o ajuste de repouso do sistema. Desativar o recurso reativa esse ajuste se o timer de Mac e tela ativos estiver parado. O ajuste continua ativo ao sair do zisla; reabra o zisla e desative o recurso diretamente para restaurar o repouso normal. Ajustes → Recursos → Ferramentas e monitoramento. Ative “Ferramentas” para usar “Mac e tela ativos com timer”; não há um interruptor separado. Abra Ferramentas e clique em “Mac e tela ativos com timer”. Defina a duração e clique em “Iniciar”. A duração padrão é de 30 minutos. Consulte o tempo restante em Ferramentas. O timer mantém a tela ligada e evita o repouso por inatividade ou com a tampa fechada mesmo se você desativar “Manter Tela Acordada”. Clique em × para encerrar antes ou espere o timer terminar. Conceda a autorização de administrador se for solicitada. A tela integrada pode desligar quando a tampa estiver fechada. O timer restaura o ajuste de repouso que alterou quando termina, quando você o cancela, quando desativa o recurso ou quando sai do zisla se “Manter Tela Acordada” estiver desativado. |
| Sistema e bateria | Configure a troca automática do modo de energia em Ajustes → Estado do sistema e limpeza → Modo de energia. |
| Entrada de voz | A entrada global de voz oferece limpeza opcional de transcrições e histórico de voz local. O LipSense permite baixar modelos de leitura labial em inglês e mandarim separadamente. A leitura labial em inglês com o LipSense é executada localmente e vem desativada. Configure o atalho e o modo de gravação em Ajustes → Entrada de Voz. Ative o LipSense uma única vez em Ajustes → Plugins. A página Entrada de Voz mostra o status da combinação e o acesso ao modelo. O reconhecimento de fala do sistema aceita chinês e inglês. O LipSense oferece modelos de leitura labial para os dois idiomas. O modelo em chinês tem cerca de 1,1 GB e é licenciado apenas para pesquisa sem fins comerciais. Para baixar o modelo de leitura labial e o vocabulário, o zisla tenta primeiro o ModelScope se a região do Mac for China continental e o Hugging Face nas demais regiões. Se o download falhar, tenta a outra fonte. Baixe o modelo em Ajustes → Entrada de Voz. O download continua ao fechar os ajustes. Acompanhe o progresso em um cartão separado na página Início da Ilha Dinâmica. Em Ajustes → Entrada de voz, escolha um idioma de reconhecimento ou siga o idioma do sistema. Baixe cada modelo de leitura labial separadamente. Com o modelo correspondente instalado e o acesso à câmera concedido, o LipSense combina áudio e leitura labial na entrada global de voz, no Glider e no Luma / Orbit. Também adiciona em Entrada de voz o modo padrão e atalhos opcionais para combinado, somente voz e somente leitura labial. Os pesos do modelo de mandarim destinam-se somente a pesquisas não comerciais. |

### Acessos e fluxos atuais

Quando outro app usa o microfone enquanto ele está silenciado, a ilha mostra brevemente esse estado. Requer macOS 14.4+.

A ilha tem 12 módulos: Início, Transferência, Área de transferência, Monitoramento de IA, Sons do teclado, Downloads, Agenda, E-mail, Notas, Mixer de volume de aplicações, Utilitários e Sistema. A bateria fica em Sistema; a apresentação na tela bloqueada é separada. Abra ferramentas PDF, de imagem e áudio em Ajustes; o estúdio abre em Ajustes ou na barra de menus. Ajuste o volume de saída e o brilho da tela lado a lado no mixer da ilha ou silencie o microfone padrão. Os alertas de uso da câmera e do microfone aparecem na ilha recolhida. Cada app mostra ícone, nome, controle de volume e botão de silenciar em uma linha. Monitores externos mostram o volume à esquerda e o brilho à direita na mesma linha.

- **Gravação e criação:** Grave tela, janela ou região com áudio do sistema, microfone e câmera opcionais. Edite legendas, zooms e efeitos de retrato e voz em várias faixas, visualize e exporte vídeo, GIF, Live Photo ou áudio. Imagem oferece 9 operações locais; áudio, 27.
  O teleprompter da barra de gravação fica sempre em primeiro plano e, por padrão, não aparece no vídeo.
- **Mixagem e reprodução:** macOS 14.4+ permite volume e silêncio por aplicação. Escolha saída no espaço de mídia e preferências do player em Ajustes.
- **Área de trabalho e reuniões:** Prévia de janelas do Dock e Command+Tab, notas contextuais de páginas/janelas/área de trabalho, contagem regressiva de 10 minutos, entrada e notas vinculadas. Agite o ponteiro ao arrastar arquivos para mostrar o destino da prateleira.
- **Resumo diário:** 8 modelos, prévia, exportação PNG manual ou agendada, métricas escolhidas e pasta independente. O briefing diário é exportado somente no horário definido e reutiliza eventos de amostragem do sistema já existentes.
- **Contas de IA:** Veja cotas de contas compatíveis, horários de redefinição, avisos de cota baixa e horários de amostragem; exporte histórico local de tokens em `.xlsx`. As cotas Gemini e Claude/GPT do Antigravity têm monitoramento, exibição e alertas independentes. As cotas de conversa do Gemini App usam um Cookie da web da conta Google escolhida; o Gemini CLI continua separado. O monitoramento de IA mostra os bots do Rakazo Desktop em execução. O Zisla importa para Pi o histórico de tokens da instalação nativa mesmo com o aplicativo fechado. O Grok Build importa turnos concluídos de ~/.grok/sessions. As datas e os modelos originais são preservados, sem duplicar o uso em novas varreduras. Os “Alertas de cota baixa” são temporários e fecham automaticamente. Para manter a cota visível, ative “Informações permanentes de cota” em Ajustes → AI. A opção está disponível para ilhas em posição personalizada e para Modo de recorte ou Posição da câmera com “Ilhas flutuantes no modo recolhido” ativado. A exibição permanente continua ativada quando as tarefas de IA terminam.
- **Ações rápidas:** Ações do aviso usam `Command+1` até `Command+0` em ordem. O gatilho adicional padrão para configurações novas é `Command+N` para a primeira ação. Atualizações preservam atalhos salvos e gatilhos apagados. Quando a região do macOS é China continental, o buscador padrão é Busca Yuanbao. Nas outras regiões, é o Google. A opção “Avisar quando o macOS não puder abrir um app” vem ativada e requer permissão de Acessibilidade.
- **Predefinições de soltar arquivos** — As Predefinições de soltar arquivos vêm ativadas. Configure-as em Ajustes → Informações → Outros → Prateleira. Dê um nome e escolha copiar para pasta, mover para pasta, mover para o lixo, ZIP, conversão de imagens, redimensionamento de imagens, conversão de áudio ou Transferência pela rede local. Escolha uma pasta de destino para as operações que geram arquivos. Solte os arquivos na predefinição da prateleira ou da janela que aparece ao sacudir o ponteiro, ou selecione arquivos na prateleira e clique na predefinição. Mover e Lixo aceitam apenas arquivos originais. A operação de mover para o lixo pede confirmação. As referências da prateleira são removidas após uma movimentação bem-sucedida. As imagens são reduzidas proporcionalmente ao lado mais longo escolhido, imagens pequenas mantêm o tamanho e o resultado é salvo em PNG. O áudio é convertido para o formato escolhido, M4A por padrão. Transferência pela rede local abre a janela de compartilhamento. Clique em Iniciar compartilhamento para criar o link. Os arquivos de destino existentes são preservados e os novos nomes recebem números. A conversão e o redimensionamento de imagens exigem libvips em Componentes de dependência. A conversão de áudio exige FFmpeg e ffprobe.
- Clique em “Esvaziar a prateleira” na barra de ferramentas e confirme para remover todos os itens. Os arquivos originais permanecem no Finder.

- **Catálogo de plug-ins:** Em Ajustes → Plug-ins, pesquise links oficiais e de terceiros por nome, ID ou URL. O catálogo fica em `mac/Resources/PluginDirectory.json`. Importe uma pasta ou um ZIP. Use Testar para ver a mensagem do manifesto ou Excluir para remover o registro local.
- **Glider (plug-in oficial, desativado por padrão):** Ative o Glider (nome provisório) em Ajustes → Plug-ins. Por padrão, use ⌃⇧A para voz, ⌃⇧B para texto e ⌃⇧C para selecionar um alvo. O campo de texto fica centralizado abaixo da Ilha Dinâmica. O campo de texto prevê a próxima ação a partir do contexto local e do histórico; pressione Tab para preenchê-lo. Em um Mac com chip da Apple e macOS 27 ou posterior, baixe o Qwen3-VL 2B em Ajustes → Glider. A página Início da Ilha Dinâmica mostra um cartão de progresso para cada download. O Glider abre o app indicado e verifica a imagem e os controles de acessibilidade da janela de destino antes de cada etapa. Confira o status do Glider em Info de IA → Executar a tarefa. Escolha um modelo local ou canal com chave de API compatível com imagens para orientar ou operar o Mac por texto ou voz (`⌘D` com o painel em foco). Requer permissões de Gravação de Tela e Acessibilidade. O modelo recebe imagens apenas da janela de destino. As requisições de imagem bloqueiam redirecionamentos HTTP, ações sensíveis exigem confirmação por padrão e pressionar Esc uma vez fecha o Glider e encerra a tarefa somente quando o painel do Glider tem foco do teclado. Plug-ins ativados com configurações aparecem em um grupo Plug-ins abaixo de Outros. Em “Aprovação de ações”, escolha “Aprovação inteligente” (padrão) ou “Agir diretamente”. Os comandos de voz aguardam uma breve pausa para concluir a transcrição antes do envio e continuam ouvindo o próximo comando após o término até você parar ou fechar o Glider.
  - “Mostrar cursor de ação” (`showCursor`) fica ativado por padrão e indica o alvo e a etapa atual. O indicador fica fora das capturas e desaparece ao parar a tarefa, pressionar Esc ou iniciar a entrada segura.
  - Em apps compatíveis, o Glider pode agir em segundo plano. Ele envia comandos de entrada somente ao destino verificado, sem mover o ponteiro do mouse. Se não puder verificar o destino, ele para.
  - Selecione um alvo e digite “click here 10 times” ou “keep clicking here”. Durante os cliques, dê outra instrução ou use “pause”, “resume” ou “stop”. Se começar por voz, o Glider continuará ouvindo durante os cliques. Recolha o painel para silenciar o microfone.
  - Nos ajustes do Glider, clique em “Importar skill” e escolha um arquivo (`.md`/`.markdown`/`.txt`) ou uma pasta. Você pode ativar, desativar ou excluir cada skill separadamente. Use `apps` no cabeçalho YAML opcional para listar nomes ou IDs de pacote dos apps. Se ficar em branco, a skill vale para todos os apps. As skills servem apenas como dicas. As regras de segurança, privacidade e confirmação continuam em vigor.
  - Nos ajustes do Glider, adicione pacotes `.app` em “Apps bloqueados” para impedir que o Glider os capture, abra ou controle (correspondência pelo Bundle ID sem diferenciar maiúsculas de minúsculas).
- **Luma · Chat de agente** (`dev.zisla.agent-chat`) Plug-in oficial desativado por padrão. Ative em Ajustes → Plug-ins e abra pela página Luma na Ilha Dinâmica ou pela Paleta de Comandos. As ferramentas rodam automaticamente com linha do tempo expansível para entradas e resultados; quando uma tarefa exigir controle da mesa, `operate_mac` aciona o Glider automaticamente se ele estiver ativado e configurado, conforme as permissões da conversa e ajuste por conversa o esforço de raciocínio (ou desativado), o tamanho de contexto e 3 modos de permissão (Perguntar sempre / Aprovar automaticamente / Acesso total). Clique com o botão direito para renomear, agrupar por pasta do Finder ou arquivar; restaure ou exclua em “Conversas arquivadas”. Feito 100% em Swift HTTP próprio, com modelos locais, 4 protocolos remotos (Compatível com OpenAI, OpenAI Responses, Compatível com Anthropic, Compatível com Gemini) em um editor no estilo Magpie (detecção de protocolo, modelo de teste, teste por modelo, lista multimodelo, ícone personalizado/obtido, mostrar/ocultar chave de API e janela de contexto detectada), além dos gateways locais CC Switch (15721) e magpie (3425) sem copiar credenciais. As automações (tarefas agendadas) ficam acessíveis pela barra lateral do Luma: agendamento único, por intervalo (a cada N minutos), diário e semanal, com modelo, modo de permissão e opção ativar/desativar por tarefa, “Executar agora” e histórico em conversa dedicada (salvo em `Luma/sessions.json`). As conversas e os arquivos ficam neste Mac. Selecione o texto de uma mensagem para comentar ou responder, crie uma ramificação a partir de uma etapa e cole ou anexe imagens e arquivos. O atalho de nova conversa (padrão: ⌃⇧N) expande a Ilha Dinâmica e abre a nova conversa no Luma. Escolha o modelo abaixo do campo de texto. Use o + à esquerda para anexos, Captura de app e Escolher captura (seletor com encaixe no estilo Glider), e o microfone ao lado de Enviar para ditar (⌘D). Atalhos padrão para Captura de app: pressione U três vezes para o Luma e R três vezes para o Orbit. Regrave-os nos ajustes do Luma ou do Orbit (uma única tecla comum dispara com três toques, uma única tecla modificadora com dois toques e uma combinação de teclas ao pressionar; atalhos de tecla única exigem Monitoramento de Entrada e as teclas pressionadas continuam sendo digitadas no app em primeiro plano). As capturas exigem Gravação de Tela e o texto de Acessibilidade exige Acessibilidade. O campo cresce de 1 a 5 linhas e depois permite rolar o texto dentro dele.
- **Orbit · Assistentes de mesa (nome provisório)** (`dev.zisla.orbit`) Extensão oficial desativada por padrão. Ative em Ajustes → Extensões e abra o Orbit na Dynamic Island para criar bots com modelos oficiais (official.json offline) ou de terceiros (third-party.json). Cada bot mantém uma conversa contínua, “Memória de longo prazo” editável (também atualizável via `update_memory`) e avatar integrado ou imagem/GIF personalizado (anima ao trabalhar, descansa ao arquivar, respeita Reduzir movimento), além de voz, rascunhos de reunião, anexos, Captura de app / Escolher captura (seletor com encaixe no estilo Glider; padrão: pressione U três vezes para o Luma e R três vezes para o Orbit; configurável nos ajustes do Luma ou do Orbit, em que uma única tecla comum dispara com três toques e uma única tecla modificadora dispara com dois toques com Monitoramento de Entrada enquanto as teclas continuam sendo digitadas no app em primeiro plano, e uma combinação dispara ao pressionar; aplicam-se as permissões Gravação de Tela e Acessibilidade) e tarefas agendadas. Salvo localmente em SQLite em Orbit/bots.sqlite, separado do Luma. Cada bot oferece esforço de raciocínio, janela de contexto e 3 níveis de permissão, chamando `operate_mac` automaticamente via Glider quando ativo e configurado ou Computer Use integrado quando o Glider está desligado. [Guia](https://wzz6423.github.io/zisla/help.html?lang=pt-BR#guide-orbit)

- Pesquise pelo teclado módulos da ilha, opções, ajustes e ferramentas. A Paleta de comandos fica ativada por padrão. Seu interruptor está em Ajustes → Recursos → Janela. Configure o atalho e Atalhos da Apple em Ajustes → Informações → Outros, a última página do grupo Informações. As escolhas e os atalhos salvos são mantidos. A paleta segue o ajuste de vidro fosco ou Liquid Glass da ilha, com a parte superior preta e a inferior translúcida. [Paleta de comandos](https://wzz6423.github.io/zisla/help.html?lang=pt-BR#guide-command-palette)

- Em Ajustes → AI → CLI e Skills, ative conforme necessário as atualizações automáticas dos CLIs instalados com suporte à verificação de versões. Em Skills, escolha os destinos e “Link simbólico” ou “Cópia de arquivos”; use “Sincronizar Skills Agora” para atualizar as cópias. Atualizações automáticas e destinos de sincronização ficam desativados em novas configurações. Os interruptores dos destinos de sincronização e dos Skills encontrados ficam no final de cada linha.
- Os destinos de sincronização de Skills abrangem o diretório de usuário padrão de cada Agent gerenciado e permanecem desativados por padrão. GLM Coding compartilha Claude Code (~/.claude/skills). Grok usa ~/.grok/skills; OpenCode usa ~/.config/opencode/skills; Pi usa ~/.pi/agent/skills.
- Em Ajustes → Informações do sistema, ative “Separado”, “Combinado” (duas linhas) ou ambos. “Ícone de status combinado” reúne bateria, Wi-Fi e uma métrica ao vivo; clique para abrir o monitoramento do sistema. Ilhas com posição personalizada também podem mostrar esses ícones.
- Em Ajustes → Rede, ative um proxy http, https, socks5 ou socks5h para comandos e verificações de atualização dos CLIs de IA, gerenciamento de dependências e ferramentas recomendadas, e downloads de mídia. O status da conexão verifica o host e a porta do proxy. Quando ativado, este proxy também é usado para consultas de cota do GPT e do Codex.
- Após copiar um comando de shell, escolha “Executar em primeiro plano” para executá-lo no Terminal ou iTerm, ou “Executar em segundo plano” para execução silenciosa. Copiar não executa o comando. A execução em primeiro plano pode solicitar permissão de Automação.

[ajuda ao usuário](https://wzz6423.github.io/zisla/help.html?lang=pt-BR#help) — A ajuda apresenta os pontos de acesso, as etapas, as permissões e os locais de salvamento. O [guia macOS](mac/README.md) lista pastas e dependências.

## Primeiros passos

### Instalar a aplicação

Baixe o DMG mais recente em [GitHub Releases](https://github.com/wzz6423/zisla/releases) ou [Gitee Releases](https://gitee.com/wzz6423/zisla/releases), monte e arraste `zisla.app` para `Applications`.

Homebrew é outra opção:

```bash
brew install --cask wzz6423/tap/zisla
```

Homebrew obtém a compilação do seu chip, então Apple Silicon e Intel baixam só sua arquitetura. O cask vem do tap de terceiros `wzz6423/tap`, e não do repositório próprio do Homebrew; instalar significa confiar nesse tap.

Após abrir, mova o ponteiro ao centro superior ou escolha **Mostrar ilha** no ícone da barra de menus. Pacotes não são notarizados; qualquer instalação exige no primeiro início **Abrir Mesmo Assim** em **Ajustes do Sistema > Privacidade e Segurança**, ou remover o atributo de quarentena manualmente:

```bash
xattr -d com.apple.quarantine /Applications/zisla.app
```

### Atualizar a aplicação

Ajustes → Feedback e atualizações reúne comentários, links do GitHub e Gitee, política de atualização, informações de versão e ações de atualização. A linha do tempo das notas nesta página mostra 3 versões por página, com o texto no idioma selecionado entre os 17 idiomas. Ao concluir uma atualização, aparece apenas um aviso breve; abra esta página para ler as notas, cuja janela não abre mais automaticamente ao iniciar. Clique em × para cancelar o download. Quando a atualização estiver pronta, escolha “Reiniciar para concluir a atualização”. Escolha “Verificar Atualizações” no controle compacto desta página e, se houver uma nova versão, “Baixar atualização”; a verificação, o progresso do download e a reinicialização ficam nesta página, sem janelas de atualização separadas. zisla atualiza via Sparkle independentemente da instalação. Para Homebrew: `brew upgrade` substitui somente uma cópia realmente anterior à do tap, porque Homebrew 5.1.6 ou posterior lê a versão no pacote. Assim não interfere no Sparkle nem deixa instalação antiga. Nomear o cask usa os registros do Homebrew e pode restaurar uma aplicação atualizada pelo Sparkle à versão do tap:  As verificações de atualização e versão dos CLIs executam no máximo uma vez por dia e mesclam loops duplicados de CLI.

```bash
brew upgrade --cask zisla
```

O tap só oferece estáveis; Preview fica em Releases e `brew upgrade` nunca muda para pré-lançamento. Nomear o cask durante Preview substitui pelo estável atual. Sparkle nunca rebaixa versão; voltar a Release mantém Preview até uma estável superá-la. `brew uninstall --cask zisla` remove a aplicação e `brew uninstall --zap --cask zisla` também remove dados locais.

### Executar a partir do código-fonte

Use Xcode 27.2 (Swift 6.4.2 e SDK do macOS 27.2) com Metal Toolchain em um Mac com chip da Apple para compilar e testar no mesmo ambiente da CI.

```bash
cd mac
swift run zisla
```

O downloader exige `yt-dlp`; `ffmpeg` é opcional. Office para PDF exige LibreOffice ou OpenOffice. Compilação, testes e pacotes estão no [guia de desenvolvimento macOS](mac/README.md).


Baterias de acessórios, catálogo de aplicativos e calendários são atualizados a cada 180 segundos em horários escalonados. Os lembretes seguem o intervalo escolhido, 45 minutos por padrão, com eventos de despertar e bloqueio em vez de consultas a cada 30 segundos.

## Projetado para não atrapalhar

- Em Ajustes → Geral → Estilo da Dynamic Island, “Aparência da Dynamic Island” oferece “Esqueumórfico” ou “Plano” (padrão); o modo esqueumórfico inclui um temporizador mecânico com tambor metálico graduado e indicador fixo, ajustável por arraste ou rolagem, preservando o formato limpo dos botões com sombreamento vítreo sutil, realces luminosos ao passar o cursor ou ativar e efeito de afundamento ao pressionar; os reflexos permanecem discretos. O tambor não altera a duração enquanto o temporizador está em execução ou pausado. “Limpar Tela” expande o preto do clique até cobrir toda a tela (instantaneamente com Reduzir movimento); “Manter Tela Acordada” esqueumórfico mantém o sol e o texto à esquerda e um fluxo luminoso dourado difuso à direita, com movimento suave contínuo só enquanto ativado e estático com Reduzir movimento. Na caixa de ferramentas no estilo skeuomórfico, os ícones de limpeza da tela, limpeza do teclado, limpeza de arquivos e Lixo ficam brancos puros em repouso. O interior dos ícones de tela, teclado e Lixo permanece transparente até o cursor passar, a ativação ou o início de uma animação.
- Clique duas vezes no conteúdo de um item do histórico da área de transferência para copiá-lo; uma marca de seleção aparece brevemente na linha. Um trackpad Force Touch também pode dar uma resposta tátil suave. Adicionar ou remover um favorito exibe uma breve confirmação no topo, mesmo quando o último favorito desaparece. Notas rápidas usa a mesma seleção de vidro móvel da barra lateral dos Ajustes. Botões de ação planos mostram um fundo e encolhem ao serem pressionados; as porcentagens do mixer sem mudo têm texto com mais contraste. Os filtros da área de transferência ficam no centro da barra de título. No modo Liquid Glass, arrastá-los mostra a mesma refração de cores dos Ajustes. A página aparece ao expandir a ilha e as trocas de módulo mantêm os efeitos de deslizamento e transição gradual. Uma onda suave de cor indica a direção do fluxo de energia no painel da bateria. Com Reduzir Movimento, o fluxo fica parado enquanto as leituras se atualizam e os botões mantêm o fundo de pressão sem mudar de tamanho. Se a busca pelo nome do lugar falhar após obter a localização, o clima mantém as coordenadas; cancelar continua interrompendo a solicitação. Ao carregar mais entradas, a barra de rolagem fica sobre a lista sem reservar uma coluna vazia. Ao mudar de página, a lista volta ao topo. Excluir uma entrada faz com que ela desapareça gradualmente; com Reduzir Movimento, ela some imediatamente.
- Admite várias telas, Spaces e aplicações comuns em tela cheia sem ativar nem tirar o foco da aplicação atual.
- Com várias telas conectadas, Ajustes → Geral → Modos de tela permite escolher para cada tela o modo Dynamic Island (posição da câmera ou personalizada), o modo notch ou ocultar. Com uma tela, esse ajuste fica oculto e vale a aparência global; ao reconectar, as configurações salvas de cada tela são restauradas. Expandir a ilha, usar ações rápidas, gravar e exibir mensagens temporárias substitui apenas a ilha da própria tela. Escolha em quais telas as notificações de atividade aparecem. Escolha separadamente preto, vidro fosco ou Liquid Glass para a ilha recolhida de cada tela em que ela aparece. Telas sem uma seleção própria usam o material global.
- Em Ajustes → Notificações e bem-estar, ative “Mostrar ilha quando inativa” para exibir uma ilha com o material escolhido para o estado recolhido no modo de recorte ou na posição da câmera quando não houver atividades. Desative a opção para ocultar a ilha inativa. Ilhas em posições personalizadas continuam visíveis. Se as telas usarem modos diferentes, o ajuste indica onde se aplica.
- Oculto, não mantém janela transparente permanente de ativação nem ciclo de quadros; eventos globais e geometria disparam expansão.
- Usa um material do sistema e fundo opaco quando Reduzir Transparência está ativo.
- A ilha expandida e as superfícies de vidro compartilhadas (como a Paleta de comandos e as Ações rápidas) seguem Ajustes → Geral → Aparência nos modos Liquid Glass e Vidro Fosco: o modo Claro transita para uma base translúcida esbranquiçada mais luminosa, enquanto o modo Escuro transita para um cinza esfumaçado (com gradientes opacos correspondentes quando Reduzir Transparência está ativado).
- Detecta recorte físico pela área segura; telas externas sem recorte usam sobreposição de mesmo contorno.

Veja decisões no [projeto de arquitetura e desempenho](mac/Docs/architecture.md).

## Privacidade e permissões

zisla pede permissão apenas quando uma função habilitada precisa dela pela primeira vez. Desative módulos em Ajustes ou revogue autorização no macOS a qualquer momento. O anel em Ajustes → Permissões mostra o número de permissões concedidas em relação ao total.

| Escopo | Limite |
| --- | --- |
| Atividade de IA | Lê apenas eventos estruturados e metadados locais. Nunca lê prompts ou respostas. |
| Área de transferência e arquivos | Histórico e Ações rápidas têm controles locais separados; Ações rápidas cuida da detecção local de links da área de transferência, além de downloads concluídos e AirDrop, independentemente do progresso do navegador. Reconhecimento ocorre no dispositivo e abrir links ou executar ações exige clique ou gatilho explícito. Transferência usa marcadores de escopo de segurança e não copia originais. |
| Notas, e-mail e voz | Notas e E-mail usam AppleScript/JXA com automação. Voz grava apenas quando ativa; organização envia texto somente ao modelo local, fornecedor remoto ou perfil CLI escolhido. |
| Downloads do navegador e mídia | Usa progresso público macOS, metadados MediaRemote e estado Core Audio. Não lê histórico de navegador. Quando faltam letras sincronizadas, o título e o artista atuais são enviados ao LRCLIB; sem uma faixa correspondente, o app também consulta NetEase Cloud Music, Kuwo Music, Kugou Music e QQ Music para obter letras e créditos completos dos artistas. Formas de onda e mixagem processam áudio local; gravação salva áudio apenas com a fonte correspondente ativa. |
| Rede | Clima, IP público, espelho de atualização, downloads, cotas habilitadas e instalação de dependências/CLI contatam seus serviços. Tradução, limpeza de voz e edição IA opcionais usam fornecedor ou CLI escolhido. Reconhecimento Apple pode usar rede conforme sistema e idioma. |

### Permissões por recurso

zisla solicita autorização no primeiro uso. Se já negou, abra o item em **Ajustes do Sistema > Privacidade e Segurança** e permita `zisla`; nomes variam entre versões.

| Permissão ou ajuste do sistema | Quando necessário | Escopo autorizado |
| --- | --- | --- |
| Controle do dispositivo e acesso a dados (Acessibilidade em algumas versões) | Inserir transcrição automaticamente no campo atual | Lê e localiza campos não protegidos por senha e entrega por APIs de acessibilidade ou `Cmd+V`. Sem autorização, ainda copia à área de transferência. |
| Microfone | Entrada de voz ou microfone do estúdio | Captura microfone escolhido para gravação ou monitoramento habilitado. |
| Reconhecimento de fala | Converter gravação em texto | Processa só fala gravada ativamente. Entrada de voz exige ambas as autorizações de microfone e reconhecimento. |
| Acesso Total ao Disco | Ver e-mail sem Mail.app aberto | Lê índice em `~/Library/Mail` para contas, remetentes, assuntos, resumos, horários e status de leitura. Esse acesso ao índice exige autorização. |
| Automação | Ler, escrever, responder, marcar ou excluir Mail.app; ler e escrever Notas | Permite controlar aplicações correspondentes; permissões Mail e Notas são revogadas separadamente. |
| Calendários; Lembretes | Usar Agenda | Lê e gerencia eventos e lembretes com autorizações separadas. |
| Serviços de Localização | Clima atual | Solicita posição uma vez, sem rastreamento contínuo. Locais manuais dispensam acesso. |
| Câmera | Espelho ou prévia/gravação do estúdio | Usa câmera escolhida durante a função ativa. |
| Monitoramento de Entrada | Sons, estatísticas, limpeza de teclado e atalhos só de modificadores ou botões laterais | Observa eventos da função; estatísticas ficam locais. Atalhos globais comuns não exigem autorização. |
| Bluetooth | Bateria de acessórios em Sistema → Bateria | Lê só informações públicas de dispositivos conectados ou pareados. |
| Gravação de Tela e Áudio do Sistema (Gravação de Tela em versões antigas) | Capturas, prévias, gravação, formas de onda e mixer | Lê imagens e fontes escolhidas. Gravação salva fontes ativas localmente; mixer exige macOS 14.4+. |
| Notificações | Avisos Pomodoro | Toca um alerta e mostra notificação local ao terminar. |
| Pastas escolhidas pelo usuário (sem autorização manual) | Transferência, importação/exportação ou pasta de download | Seletor do sistema concede acesso à pasta escolhida. Não exige Acesso Total ao Disco. |

Revogar permissão desativa só o recurso correspondente. Se continuar indisponível após alterar ajuste, feche e reabra zisla e tente novamente.

O [guia macOS](mac/README.md) documenta todas as permissões e comportamento de rede.

## Documentação

| Documento | Finalidade |
| --- | --- |
| [Guia de desenvolvimento macOS](mac/README.md) | Módulos, IA, compilação, testes, desempenho em JSONL para depuração/versão oficial, permissões e limites. |
| [Guia do site (inglês)](../../../web/README.md) | Desenvolvimento local, produção e links atuais. |
| [Guia do vídeo de lançamento (inglês)](../../../promo/README.md) | Prévia Remotion, renderização, composições, trilhas e licenças. |
| [Projeto de arquitetura e desempenho](mac/Docs/architecture.md) | Ativação superior, janelas, concorrência, mídia e segurança. |
| [Referência de integração CLI](mac/Docs/cli-reference.md) | Fornecedores, comandos, campos e códigos de `zislactl`. |
| [Projeto de assinatura e publicação](mac/Docs/releasing.md) | Assinatura, notarização, DMG, canais e aceitação. |
| [Guia de contribuição](CONTRIBUTING.md) | Ambiente, branches, commits e requisitos PR. |

## Contribuir

Issues e pull requests são bem-vindas. Leia o [guia de contribuição](CONTRIBUTING.md). Relate segurança em privado por [GitHub Security Advisories](https://github.com/wzz6423/zisla/security/advisories/new), em vez de issue pública.

## Licença

[PolyForm Noncommercial License 1.0.0](../../../LICENSE.md). Uso não comercial é permitido; venda ou qualquer uso comercial é proibido.
