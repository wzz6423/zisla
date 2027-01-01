import { createCatalog } from './createCatalog';

export const ptBR = createCatalog({
  meta: {
    documentTitle: 'zisla · Espaço de trabalho dinâmico',
    description:
      'zisla é um espaço nativo do macOS para tarefas de IA, relatórios diários e edição de gravações, com mascotes personalizados, capturas e permissões reunidos.',
    ogTitle: 'zisla · Coloque o que está acontecendo onde você pode ver',
    ogDescription:
      'Mantenha tarefas de IA e seu dia à vista, grave e edite no Mac, importe seu mascote e gerencie permissões em um lugar.',
  },
  tagline: 'Espaço de trabalho dinâmico nativo para macOS',
  header: {
    navAriaLabel: 'Navegação principal',
    brandHomeAriaLabel: 'Início do zisla',
    menuOpenLabel: 'Abrir menu de navegação',
    menuCloseLabel: 'Fechar navegação',
    menuButtonTitle: 'Abrir navegação',
    navItems: {
      help: "Ajuda",
      showcase: 'Recursos',
      ai: 'Fluxo de IA',
      download: 'Baixar',
      changelog: 'Registro de alterações',
      faq: 'Perguntas frequentes',
      developers: 'Desenvolvedores',
    },
    downloadCta: 'Baixar',
    downloadCtaAriaLabel: 'Ir para a seção de download',
    languageLabel: 'Idioma da interface',
    themeLabel: 'Aparência',
    themeModes: { auto: 'Automático (sistema)', light: 'Modo claro', dark: 'Modo escuro' },
  },
  hero: {
    eyebrow: 'ESPAÇO DE TRABALHO NATIVO PARA MACOS',
    title: 'zisla<br><em>O que está acontecendo,<br>bem onde você pode ver.</em>',
    lede:
      'Reúna tarefas de IA, mídia, arquivos e agenda no topo da tela. Depois de copiar algo, uma barra de ações rápidas separada mostra uma prévia e sugere o próximo passo. Ela aparece quando necessário e sai do caminho quando você termina.',
    downloadCta: 'Baixar',
    downloadCtaAriaLabel: 'Baixar',
    sourceCta: 'Ver código',
    sourceCtaAriaLabel: 'Ver o código-fonte do zisla no GitHub',
    hints: [
      'Mova o cursor para o topo da tela para expandir, sem clicar',
      'Depois de copiar, pressione Command+N para o próximo passo inteligente',
      'Recolhe sozinha sem interromper seu trabalho',
    ],
  },
  proof: {
    ariaLabel: 'Visão geral do produto',
    items: {
      modules: { title: '{count} módulos no topo', desc: 'Ative os fluxos de que precisa' },
      os: { title: 'macOS 14+', desc: 'Uma experiência de desktop nativa' },
      displays: { title: 'Vários monitores', desc: 'Funciona em telas com notch e externas' },
      local: { title: 'Local primeiro', desc: 'O estado da IA nunca lê suas conversas' },
    },
  },
  showcase: {
    eyebrow: 'UM PONTO DE ENTRADA / FLUXOS DIÁRIOS',
    title: 'Fluxos do dia a dia, <span>no topo da tela.</span>',
    lede:
      'De tarefas de IA ao clipboard, agenda e estado do sistema, o zisla reúne fluxos espalhados em um único ponto de entrada.',
    ariaLabel: 'Catálogo de recursos do zisla',
    summaryMono: '{modules} MÓDULOS / {groups} FLUXOS',
    summaryLede:
      "Estes recursos refletem o código-fonte atual, incluindo implementações ainda não lançadas. Consulte as notas da versão instalada para verificar a disponibilidade.",
    summaryNote:
      '{modules} módulos no topo e {features} recursos independentes, de prévias de janelas e capturas à gestão de IA e aos apps recomendados.',
    groupNames: {
      island: 'Fluxos no topo',
      ai: 'Fluxo de IA',
      daily: 'Informações diárias',
      tools: 'Utilitários',
    },
    groupCount: '{count} módulos',
    pointsAriaLabel: 'Destaques de {name}',
    modules: {
      dashboard: {
        name: 'Início',
        caption:
          'Cartões dinâmicos aparecem apenas durante uma sessão de foco, tarefa de IA, download ou cartão de status enviado; quando nada acontece, não ocupam espaço. A página inicial agrupa as tarefas de IA em andamento por aplicativo e exibe diretamente os cartões de status enviados com zislactl card-update junto com ações rápidas opcionais.',
        points: ['Aparece sob demanda', 'Progresso em tempo real', 'Layout adaptável'],
      },
      shelf: {
        name: 'Prateleira',
        caption: "Guarde arquivos na prateleira para pesquisar, selecionar e compartilhar. Crie ZIP ou PDF, redimensione ou converta imagens e envie mídia para notas ou estúdio. Clique com o botão direito em um item da prateleira para fixá-lo na mesa. A opção “Manter capturas guardadas editáveis” vem ativada por padrão. Escolha “Continuar editando” no cartão da captura na prateleira. As Predefinições de soltar arquivos copiam ou movem arquivos, criam ZIP, movem originais para o lixo, redimensionam ou convertem imagens, convertem áudio e abrem Transferência pela rede local. Compartilhe os arquivos selecionados pela rede local com um código QR ou link reutilizável, válido de 1 a 60 minutos. Para baixar, os dois dispositivos precisam permanecer na mesma rede local.",
        points: ['Busca, lotes e Predefinições de soltar arquivos', 'Imagens para PDF e Notas rápidas', 'Editar vídeos no estúdio'],
      },
      clipboard: {
        name: 'Clipboard',
        caption:
          "Pesquise o histórico local e texto em imagens. Filtre por tipo ou aplicativo, salve favoritos e envie itens para Notas rápidas. Ative a Colagem em sequência para reunir textos, imagens e arquivos na ordem de cópia e colá-los um por vez com atalhos personalizáveis ou pela barra de menus.",
        points: ["Histórico dentro da ilha", "Filtro por tipo", "Fila de colagem em sequência"],
      },
      aiMonitor: {
        name: 'Monitor de IA',
        caption:
          'Reúne tarefas e estados de CLIs de IA, apps de desktop e IDEs. Dados numéricos confiáveis geram tendências de tokens e o mapa de contribuições; escolha uma data para ver tokens de entrada, saída e totais por provedor e modelo. Consulte o histórico nos Ajustes, exporte tudo em .xlsx ou apague. Mostra cotas reais, horários de redefinição e alertas de cota baixa, incluindo janelas 5h/7d e orçamentos do Grok Build em dólares quando disponíveis. Não lê o texto dos prompts nem das respostas. Os layouts compactos também mostram a cota restante em anéis. Escolha as regiões das contas de forma independente; os registros diários e as cores da cota restante são consistentes em todos os layouts. As cotas Gemini e Claude/GPT do Antigravity têm monitoramento, exibição e alertas independentes. As cotas de conversa do Gemini App usam um Cookie da web da conta Google escolhida; o Gemini CLI continua separado. O histórico de tokens inclui o uso salvo nos bancos de dados locais de conversas do Antigravity. O Grok Build importa inicialmente até 168 dias de uso e depois lê os novos dados com sobreposição de 24 horas. As cotas mensais de terceiros do Google AI Ultra são exibidas de forma independente por agente como OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini e fx · Gemini; Amp · Gemini aparece como sem suporte local.',
        points: ['Tarefas de várias ferramentas de IA', 'Histórico por modelo e exportação .xlsx', 'Cotas e horários de redefinição'],
      },
      keyboardSound: {
        name: 'Sons do teclado',
        caption:
          'Reproduz 20 sons mecânicos integrados para teclas globais, com volume ajustável e variação natural de tom, além de sons de soltura quando disponíveis. Ative as estatísticas locais para ver resumo, tendências, histórico, linha do tempo de apps e mapa por tecla F1-F12. Totais de voz, duração do ditado, velocidade e tempo economizado também aparecem no painel do teclado. Novas configurações ativam sons e estatísticas, com controles separados.',
        points: ['20 sons integrados', 'Som de soltura e variação de tom', 'Estatísticas com controle separado'],
      },
      download: {
        name: 'Downloader',
        caption:
          "Cole um link ou deixe o zisla identificá-lo no clipboard quando ativado. Escolha vídeo ou áudio e baixe para a pasta padrão ou outra de sua escolha. Links compatíveis exibem ícone de origem, progresso em porcentagem e uma animação de ondas ao concluir. Escolha a pasta de downloads em Ajustes → Local de salvamento, separada de capturas e gravações. Links Bilibili baixam a parte selecionada. Gerencie os componentes em Ajustes → Componentes necessários e escolha atualizar diariamente os que já estão instalados. O componente oficial yt-dlp inclui imitação de navegador. O Zisla a verifica offline antes da instalação ou substituição; curl-impersonate não precisa ser instalado separadamente. Um proxy opcional atende downloads de mídia, solicitações de CLIs de IA e ferramentas gerenciadas.",
        points: ['Modos vídeo / áudio', 'Pasta padrão ou personalizada', 'Origem e progresso ao vivo'],
      },
      agenda: {
        name: 'Agenda e clima',
        caption:
          'Mostra o tempo da sua localização e de até seis lugares escolhidos. Consulte, adicione ou exclua eventos e lembretes e marque os lembretes como concluídos. Eventos com link de reunião exibem uma contagem regressiva 10 minutos antes do início e permitem entrar com um clique. Crie uma nota de reunião ou vincule e desvincule notas contextuais existentes. O horário de atualização da lista do tempo aparece no cabeçalho, à esquerda do botão de atualizar. Quando faltam dados meteorológicos, outras fontes complementam o resultado mais completo; os dados disponíveis são mantidos se o restante não puder ser obtido.',
        points: ['Tempo e calendário', 'Contagem regressiva de 10 minutos', 'Entrar e vincular notas'],
      },
      mail: {
        name: 'Mail',
        caption:
          'Lê as contas ativadas no Mail. Veja a caixa de entrada, marque uma mensagem ou todas as mensagens exibidas na lista como lidas, responda, escreva e mova mensagens para o Lixo dentro da ilha. Escolha anexos ao escrever; permissões ausentes têm orientação clara. A caixa de entrada é atualizada em segundo plano a cada 5 minutos. A lista de e-mails rola apenas na vertical; remetentes, assuntos e prévias longos são truncados no fim da linha. Quando a lista pode rolar, a barra de rolagem permanece visível sem alterar a largura das linhas. Se a mensagem selecionada ainda estiver na lista, ela volta a ser exibida ao reabrir a ilha.',
        points: ['Contas do Mail', 'Responder e redigir na ilha', 'Permissões transparentes'],
      },
      quickNotes: {
        name: 'Notas rápidas',
        caption:
          'Usa o app Notas do sistema para ver, editar, criar e excluir notas com prévia Markdown ao vivo, e ir direto às primeiras nove notas com Command+1 a 9. Os rascunhos são gravados de volta automaticamente. Veja anexos manuscritos e edite o texto antes ou depois deles preservando os originais. Navegue entre notas com Command e as setas. O texto colado segue a tipografia nativa do corpo do texto.',
        points: ['Dados nas Notas', 'Editor Markdown', 'Rascunhos salvos automaticamente'],
      },
      volumeMixer: {
        name: 'Mixer de volume por aplicativo',
        caption: 'Ajuste o volume e silencie separadamente os apps que reproduzem áudio. Requer macOS 14.4 ou posterior e permissão de gravação de áudio do sistema. O volume é lembrado por aplicativo, e fontes de áudio desatualizadas desaparecem quando a reprodução para. Ajuste o volume de saída e o brilho da tela lado a lado no mixer da ilha ou silencie o microfone padrão. Os alertas de uso da câmera e do microfone aparecem na ilha recolhida. Quando outro app usa o microfone enquanto ele está silenciado, a ilha mostra brevemente esse estado. Cada app mostra ícone, nome, controle de volume e botão de silenciar em uma linha. Monitores externos mostram o volume à esquerda e o brilho à direita na mesma linha.',
        points: ['Volume por app', 'Silenciar separadamente', 'macOS 14.4+'],
      },
      toolbox: {
        name: 'Utilitários',
        caption:
          'Temporizador de foco, manter a tela ligada, limpeza de tela e de teclado que também bloqueia F1-F12, teleprompter, espelho e Lixo na mesma página. Pause, continue ou reinicie o Pomodoro e acompanhe o progresso nas visualizações compactas horizontal e vertical. Inicie a limpeza de arquivos desnecessários nos utilitários com suas configurações de limpeza do sistema e acompanhe o progresso e os resultados na ilha. O nome do temporizador vale apenas para a sessão atual e volta ao padrão quando ela termina ou é cancelada. Na ilha recolhida, o sol indica que a tela continua ligada e o notebook indica que o repouso por inatividade está bloqueado. Use várias contagens regressivas com nome junto com o Pomodoro. Pause, retome ou cancele cada uma. O recorte da tela mostra a próxima a terminar, e a ilha flutuante mostra até duas linhas. Ativar Manter Tela Acordada desativa o ajuste de repouso do sistema. Desativar o recurso reativa esse ajuste se o timer de Mac e tela ativos estiver parado. O ajuste continua ativo ao sair do zisla; reabra o zisla e desative o recurso diretamente para restaurar o repouso normal. “Mac e tela ativos com timer” faz parte de Ferramentas sem interruptor separado. Mantém a tela ligada e evita o repouso por inatividade ou com a tampa fechada durante o tempo escolhido (30 minutos por padrão). Conceda a autorização de administrador se for solicitada. Consulte o tempo restante ou cancele antes. Na caixa de ferramentas no estilo skeuomórfico, os ícones de limpeza da tela, limpeza do teclado, limpeza de arquivos e Lixo ficam brancos puros em repouso. O interior dos ícones de tela, teclado e Lixo permanece transparente até o cursor passar, a ativação ou o início de uma animação.',
        points: ['Temporizador de foco', 'Bloqueia F1-F12 durante a limpeza', 'Teleprompter e espelho · fechar com × no canto superior direito · ao fechar, redimensionamento centralizado e transição suave para o conteúdo da ilha'],
      },
      system: {
        name: 'Estado do sistema',
        caption:
          "Monitora CPU, GPU, memória, disco, rede, ventoinhas e temperatura NVMe SMART disponível. Consulte o histórico por minuto em um período, exporte .xlsx ou apague nos Ajustes. Veja saúde, ciclos, temperatura e capacidade da bateria, carga de aparelhos próximos e IPv4/IPv6 públicos. Escolha modos automáticos de energia na tomada e na bateria, com modo de baixo consumo opcional em 20% ou menos. Carregue imediatamente até 100% quando o macOS permitir. Revise caches, registros, preferências residuais e espaços de IA órfãos antes de enviá-los ao Lixo; a limpeza opcional pode ocorrer a cada 7, 15 ou 30 dias. A limpeza agendada vem desativada; escolha apenas itens confiáveis ou todos os itens processáveis, inclusive os que precisam de revisão. Execute a limpeza em segundo plano e acompanhe o progresso e os resultados na ilha. Encontre instalações duplicadas e arquivos deixados por atualizações de aplicativos. Os ícones de monitoramento podem ficar separados, em duas linhas ou em um ícone de status combinado. Os gráficos carregam o intervalo de datas escolhido; as exportações preservam o histórico completo. Configure a troca automática do modo de energia em Ajustes → Estado do sistema e limpeza → Modo de energia.",
        points: ['Monitoramento no nível do chip', 'Gráficos de histórico e exportação .xlsx', 'Revise antes de mover para o Lixo'],
      },
    },
  },
  extensions: {
    eyebrow: 'DENTRO E FORA DA ILHA',
    title: 'Longe da ilha, <span>ainda uma ferramenta de desktop.</span>',
    lede:
      'Capturas, ferramentas de imagem e áudio, ditado, mídia, downloads do navegador e gerenciamento de IA aparecem onde são fáceis de acessar.',
    ariaLabel: 'Recursos de desktop independentes',
    summaryMono: 'ALÉM DA ILHA',
    summaryLede: 'Recursos frequentes, cada um em seu lugar natural.',
    summaryNote:
      'Prévias de janelas, capturas e ações rápidas ficam à mão; os apps recomendados ajudam você a descobrir mais ferramentas para o desktop.',
    features: {
      floatingIsland: {
        title: 'Uma ilha flutuante que se adapta',
        description: 'Use a posição da câmera ou escolha uma posição na borda da tela. A posição personalizada é lembrada ao trocar de modo. Layouts compactos horizontais e verticais ajustam o comprimento a ícones, tarefas de IA, downloads e mídia, com uma opção para exibir mais informações. Reordene os módulos arrastando em Ajustes → Layout da Dynamic Island ou restaure a ordem padrão. Na mesma página, você pode definir a prioridade das informações de status compactas. Com várias telas conectadas, Ajustes → Geral → Modos de tela permite escolher para cada tela o modo Dynamic Island (posição da câmera ou personalizada), o modo notch ou ocultar. Com uma tela, esse ajuste fica oculto e vale a aparência global; ao reconectar, as configurações salvas de cada tela são restauradas. Expandir a ilha, usar ações rápidas, gravar e exibir mensagens temporárias substitui apenas a ilha da própria tela. Escolha em quais telas as notificações de atividade aparecem. Escolha separadamente preto, vidro fosco ou Liquid Glass para a ilha recolhida de cada tela em que ela aparece. Telas sem uma seleção própria usam o material global. Com a ilha expandida, pressione Command+Seta para a esquerda ou Command+Seta para a direita para percorrer os módulos visíveis em ciclo. “Ilhas flutuantes no modo recolhido” vem desativado. No recorte ou na posição da câmera, avisos temporários, cotas e progresso de downloads aparecem em cápsulas laterais. Cada lado comporta no máximo uma cápsula. O silenciamento do microfone é um aviso temporário que segue a prioridade dos lembretes temporários e se recolhe automaticamente após a duração de retorno visual existente. Não há ícone permanente para um dispositivo silenciado. Todas as cápsulas têm a mesma altura que a cápsula de mudo. Tarefas de IA prolongadas e mídia permanecem na ilha principal. Nos dois estilos de cota, o ícone do provedor fica no centro do anel. O estilo compacto mostra apenas o anel e o ícone; o detalhado acrescenta os valores. A largura da cápsula detalhada se ajusta ao conteúdo. O mascote se desloca para fora no próprio lado. Na animação ao estilo do iPhone, a cápsula se afasta da ilha principal, esticando uma ponte mais grossa junto à ilha principal e mais fina em direção à cápsula, espelhada à esquerda e à direita, que se estreita até se romper. Em repouso, a cápsula fica totalmente separada. Ao desaparecer, ela inverte o movimento e volta a se unir à ilha principal. As cápsulas continuam visíveis nas capturas de tela. Todas as ilhas flutuantes e pontes temporárias herdam o material recolhido escolhido — preto, vidro fosco ou Liquid Glass —, incluindo a seleção de cada tela. Em Ajustes → Geral → Estilo da Dynamic Island, “Aparência da Dynamic Island” oferece “Esqueumórfico” ou “Plano” (padrão); o modo esqueumórfico inclui um temporizador mecânico com tambor metálico graduado e indicador fixo, ajustável por arraste ou rolagem, preservando o formato limpo dos botões com sombreamento vítreo sutil, realces luminosos ao passar o cursor ou ativar e efeito de afundamento ao pressionar; os reflexos permanecem discretos. O tambor não altera a duração enquanto o temporizador está em execução ou pausado. “Limpar Tela” expande o preto do clique até cobrir toda a tela (instantaneamente com Reduzir movimento); “Manter Tela Acordada” esqueumórfico mantém o sol e o texto à esquerda e um fluxo luminoso dourado difuso à direita, com movimento suave contínuo só enquanto ativado e estático com Reduzir movimento. A ilha expandida e as superfícies de vidro compartilhadas (como a Paleta de comandos e as Ações rápidas) seguem Ajustes → Geral → Aparência nos modos Liquid Glass e Vidro Fosco: o modo Claro transita para uma base translúcida esbranquiçada mais luminosa, enquanto o modo Escuro transita para um cinza esfumaçado (com gradientes opacos correspondentes quando Reduzir Transparência está ativado). Em Ajustes → Geral → Estilo do Dynamic Island, “Cenários de estações, festas e cidades” (desativado por padrão) adiciona detalhes discretos nos cantos que seguem automaticamente a estação atual, festivais e o idioma do app (além de efeitos sutis do clima no campo de busca e no cabeçalho dos Ajustes quando o clima está ativo), permanecendo estático com Reduzir Movimento. “Espelhar notificações do sistema” (desativado por padrão, em Ajustes → Recursos → Informações e notificações) espelha banners do macOS de outros apps na Ilha Dinâmica por acesso de Acessibilidade orientado a eventos, sem polling. Clique para abrir o app de origem ou pressione × para fechar; os alertas do próprio Zisla são excluídos.',
        detail: 'Posição personalizada · Ícones persistentes · Informações adaptáveis · Nova conexão substitui o aviso anterior',
      },
      dailyBriefing: {
        title: 'Seu dia em um relatório diário',
        description: "Escolha entre oito modelos, selecione dados de uso, digitação, sistema e atividade zisla e confira a prévia. Exporte um PNG manualmente ou em um horário diário. O histórico de Tempo de Uso entra quando ativado e disponível. Escolha uma pasta de exportação independente em Ajustes → Local de salvamento. Também é possível incluir as cotas reais das contas e o horário da consulta. A exportação automática é agendada para o horário escolhido e reutiliza as medições existentes do sistema.",
        detail: '8 modelos · Conteúdo à escolha · Prévia e exportação PNG agendada',
      },
      userCare: {
        title: 'Lembretes durante o trabalho',
        description: 'Ajuste o intervalo para pausas, água, movimento e descanso dos olhos. As mensagens variam conforme o tema e o horário do dia. Pausas naturais, bloqueio e repouso reiniciam a contagem. Concluir o foco ou trabalhar com notas pode mostrar um retorno breve. Ative ou desative nos Ajustes.',
        detail: 'Intervalo ajustável · Mensagens por horário · Emojis e kaomojis aleatórios',
      },
      contextNotes: {
        title: 'Notas ligadas a um lugar',
        description: 'Salve uma nota editável para uma página, janela ou mesa e veja-a ao voltar. Anexe uma captura de janela, gerencie as notas na prateleira e configure lembretes recorrentes de uma hora a três dias, ou desative-os.',
        detail: 'Notas de localização · Capturas de janelas · Lembretes recorrentes',
      },
      recording: {
        title: 'Grave e edite no estúdio',
        description: "Grave tela, janela ou região, edite faixas, legendas e efeitos de retrato/voz e exporte. HDR em aparelhos compatíveis e importação da prateleira. É possível incluir a Ilha Dinâmica ao gravar a tela ou uma região. A opção vem desativada e não se aplica à gravação de uma única janela. O teleprompter da barra de gravação fica sempre em primeiro plano e, por padrão, não aparece no vídeo.",
        detail: 'Efeitos de retrato e voz · Rastros coloridos do cursor · Reprodução e exportação multifaixa',
      },
      permissions: {
        title: 'Permissões do sistema em um lugar',
        description: "Veja os estados em Ajustes → Permissões, inicie pedidos compatíveis ou abra a página correspondente do sistema. O estado das permissões é atualizado após a concessão do acesso. Uma ajuda para arrastar o aplicativo facilita as permissões que exigem adicioná-lo. O anel em Ajustes → Permissões mostra o número de permissões concedidas em relação ao total.",
        detail: "Estado das permissões · Pedidos e links",
      },
      imageTools: {
        title: 'Ferramentas de imagem',
        description: 'Nove ferramentas locais nos Ajustes: comprimir; converter PNG, JPEG, WebP, AVIF e JPEG XL; redimensionar e recortar; comparar o menor formato; girar e espelhar; marcas d’água; mosaico e desfoque; reconhecer texto e tabelas; remover fundos. Exporte em lote ou em ZIP, com pasta própria em Ajustes → Local de salvamento. Posicione uma marca de texto ou imagem uma vez ou repetida em toda a página e ajuste cor (apenas texto), posição (marca única), tamanho, opacidade, rotação e espaçamento (repetição).',
        detail: '9 ferramentas locais · Cinco formatos · Exportação em lote e ZIP · Animações por operação',
      },
      audioTools: {
        title: 'Ferramentas de áudio',
        description: 'Vinte e sete operações locais nos Ajustes, como converter, comprimir, recortar, dividir, unir e mixar, extrair áudio de vídeo, normalizar LUFS, fades, velocidade e tom, redução de ruído e remoção de silêncio, EQ, dinâmica, canais e tags. Requer FFmpeg e ffprobe; escolha um arquivo ou pasta ao exportar.',
        detail: '27 operações locais · Edição e mixagem · FFmpeg e ffprobe · Animações por operação',
      },
      pdf: {
        title: 'Ferramentas de PDF',
        description: "Disponível nos Ajustes. 13 operações no próprio Mac: unir, dividir, girar, recortar, converter imagens e arquivos Office, renderizar imagens, extrair texto, adicionar marcas d’água e números de página, criptografar, remover senha e editar metadados. Uma única página de marcas d’água reúne texto e imagens, com posição única ou repetição em toda a página e ajustes de cor (apenas texto), posição (marca única), tamanho, opacidade, rotação e espaçamento (repetição). O texto do documento continua selecionável. A exportação com marca d’água preserva a página de destino, a posição e o zoom dos links internos do PDF.",
        detail: '13 ferramentas no dispositivo · Una na ordem que quiser · Nada sai do seu Mac · Animações por operação',
      },

      windowPreviews: {
        title: 'Veja a janela e clique para alternar',
        description:
          'Veja janelas pelo Dock ou com Command-Tab e clique no cartão para ativar a janela. As janelas ficam ordenadas da mais antiga (esquerda) para a mais recente (direita), e passar o ponteiro sobre um cartão do Dock mostra temporariamente a janela na tela antes do clique. Novas configurações ativam esse recurso; gerencie-o e suas permissões nos Ajustes. Janelas fechadas ou duplicadas são filtradas; as prévias do Dock ficam ocultas enquanto um menu de contexto está aberto.',
        detail: 'Dock e Command-Tab · Trocar de janela com um clique · Configurável',
      },
      capture: {
        title: 'Capturas, rolagem e fixação',
        description: 'Com Seleção inteligente de regiões, Retângulo e Marca-texto acompanham textos e links em várias linhas. O raio dos cantos do retângulo é ajustável. ' +
          'Capture, fixe ou una capturas com rolagem usando atalhos personalizáveis. Destaque áreas, extraia partes da imagem, arredonde cantos e preserve anotações ao exportar. Reconheça e copie texto, traduza e copie o resultado ou exporte tabelas reconhecidas como .xlsx. Guarde capturas na prateleira. Os ajustes verificam conflitos com voz e Ações Rápidas. A caixa de diálogo abre na pasta de capturas definida em Ajustes → Local de salvamento. Capturas fixadas permanecem ao capturar novamente. Capturas longas podem usar rolagem automática lenta; dispositivos compatíveis podem capturar HDR. A seleção automática de janelas inclui a janela de ajustes do zisla. As imagens fixadas acompanham o tamanho da moldura ao usar o zoom da barra de ferramentas ou do trackpad, ou ao arrastar um canto. A opção “Manter capturas guardadas editáveis” vem ativada por padrão. Escolha “Continuar editando” no cartão da captura na prateleira. “Aplicar edições” atualiza o mesmo item e mantém o editor aberto. Depois de fixar uma imagem, inicie outra captura e passe o ponteiro sobre a imagem fixada para ajustar a seleção à janela dela. A ocultação inteligente procura localmente o texto sensível selecionado e o cobre com desfoque ou mosaico. Ajuste a intensidade; o desfoque começa no nível médio. O mosaico substitui a área coberta por blocos sintéticos opacos, sem amostrar os pixels originais.',
        detail: 'Destaque e extração · Reconhecimento, tradução e cópia · Cantos arredondados e .xlsx',
      },
      voice: {
        title: 'Entrada de voz e limpeza',
        description:
'Alterne com uma tecla ou segure para falar usando o reconhecimento do sistema, com vocabulários especializados e palavras personalizadas. Se quiser, use Ollama, LM Studio ou um modelo remoto para corrigir a transcrição preservando o sentido e formatar itens enumerados explicitamente. Ajustes → Monitor e Limpeza do Sistema pode apagar áudio com mais de 7, 15 ou 30 dias e manter as transcrições; a limpeza automática vem desativada. O plugin oficial opcional “LipSense” (dev.zisla.lip-reading, desativado por padrão) permite baixar separadamente modelos locais de leitura labial em inglês e mandarim e descarrega o modelo inativo. Configure o atalho e o modo de gravação em Ajustes → Entrada de Voz. Ative o LipSense uma única vez em Ajustes → Plugins. A página Entrada de Voz mostra o status da combinação e o acesso ao modelo. O reconhecimento de fala do sistema aceita chinês e inglês. O LipSense oferece modelos de leitura labial para os dois idiomas. O modelo em chinês tem cerca de 1,1 GB e é licenciado apenas para pesquisa sem fins comerciais. Para baixar o modelo de leitura labial e o vocabulário, o zisla tenta primeiro o ModelScope se a região do Mac for China continental e o Hugging Face nas demais regiões. Se o download falhar, tenta a outra fonte. Baixe o modelo em Ajustes → Entrada de Voz. O download continua ao fechar os ajustes. Acompanhe o progresso em um cartão separado na página Início da Ilha Dinâmica. Em Ajustes → Entrada de voz, escolha um idioma de reconhecimento ou siga o idioma do sistema. Baixe cada modelo de leitura labial separadamente. Com o modelo correspondente instalado e o acesso à câmera concedido, o LipSense combina áudio e leitura labial na entrada global de voz, no Glider e no Luma / Orbit. Também adiciona em Entrada de voz o modo padrão e atalhos opcionais para combinado, somente voz e somente leitura labial. Os pesos do modelo de mandarim destinam-se somente a pesquisas não comerciais.',
        detail: 'Dois modos de gravação · Vocabulários e palavras-chave · Limpeza opcional',
      },
      media: {
        title: 'Mídia e sons ambientes do sistema',
        description:
          'Controle o que está tocando no topo da ilha ou escolha um som ambiente do macOS. Ele pode parar ao bloquear a tela, iniciar o protetor ou suspender o monitor. Escolha uma onda ou brilho da capa; o progresso também aparece nos layouts compactos e flutuantes. Confira todos os artistas da faixa e acompanhe a letra no ritmo da música. No estado recolhido, o modo detalhado volta automaticamente ao modo compacto quando não há letra sincronizada ou durante a reprodução de vídeo. Se os metadados globais do MediaRemote estiverem ausentes ou apontarem para outro app, o zisla consulta o app de áudio ativo pelo identificador do pacote para exibir o título do conteúdo antes de recorrer ao nome do app.',
        detail: 'Controle de reprodução · Letras sincronizadas · Parada automática',
      },
      browserDownloads: {
        title: 'Progresso de downloads do navegador',
        description:
          'Detecta downloads do Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera e Arc, mostrando origem e progresso ao vivo no topo. O progresso mostra o nome real do arquivo de destino quando o navegador o fornece. A presença de um arquivo .crdownload na pasta temporária do sistema, por si só, não exibe um cartão de download. Arquivos .part de ferramentas de linha de comando não criam cartões de download do navegador. Quando o arquivo temporário desaparece, o cartão é ocultado após cerca de 0,5 segundo. Uma transferência confirmada depois ainda oferece Abrir pasta.',
        detail: '8 navegadores · Detecção de origem · Aviso de conclusão',
      },
      copyAssistant: {
        title: 'Ações rápidas e próximos passos',
        description:
          "Quando ativado, mostra uma prévia de textos, links, arquivos ou imagens copiados em uma barra separada e sugere abrir, mostrar no Finder, buscar, traduzir, calcular ou salvar, somente após sua confirmação. Abra a pasta do arquivo pelas ações rápidas após um download do navegador ou uma transferência AirDrop. Aceita pastas padrão e escolhidas no Chrome, com ativação independente do progresso dos downloads. IPs têm ações separadas para consulta e abertura do link. A conversão reconhece subunidades monetárias e o catálogo inclui Emoji 18.0. Textos e imagens salvos usam a pasta independente de Ações rápidas em Ajustes → Local de salvamento. Se um app não abrir, as Ações rápidas verificam sua integridade, assinatura e a política de segurança do macOS. Após passar nas verificações, podem remover os atributos de quarentena e abrir o app. Reordene as ações de cada tipo reconhecido em Ajustes → Ações rápidas. Valores aceitam símbolos regionais e códigos de moeda com prefixo. A detecção de comandos aceita here-documents. Escolha Busca Yuanbao ou outro buscador em Ajustes → Ações rápidas → Buscador. Também podem buscar palavras-chave copiadas em Notas Rápidas e no histórico da área de transferência (excluindo itens idênticos) conforme a Prioridade de correspondência (Notas Rápidas primeiro ou Área de transferência primeiro) em Ajustes → Ações rápidas, copiando o resultado para você colar. A opção “Avisar quando o macOS não puder abrir um app” vem ativada e requer permissão de Acessibilidade. Uma ação explícita executa comandos copiados no Terminal ou iTerm, ou silenciosamente em segundo plano.",
        detail: 'Reconhecimento local · Correspondência em Notas e histórico · Command+N por padrão',
      },
      aiManagement: {
        title: 'Gestão de CLIs de IA e Skills',
        description:
          "Detecte, instale, atualize e remova CLIs de IA nos Ajustes, além de revisar e gerenciar Skills locais para alternar menos entre terminais e ferramentas. Escolha atualizações automáticas para os CLIs instalados com suporte à verificação de versões e sincronize Skills por link simbólico ou cópia.",
        detail: 'Detectar e instalar · Atualizar e remover · Skills locais',
      },
      pet: {
        title: 'Mascote da ilha',
        description: 'Os mascotes ficam visíveis em uma grade de 6 colunas, com os importados primeiro e rolagem vertical dentro de uma área de 300 pontos de altura. Importe mascotes pelo topo dessa área e remova os importados nos próprios cartões. Escolha no catálogo ampliado de animais e personagens ou importe uma imagem, animação ou vídeo compatível com um nome próprio. Veja uma prévia dos mascotes e mantenha um fixo ou deixe o zisla sortear um da sua lista à meia-noite no horário local ou em um intervalo personalizado. Posicione o mascote em um lado da ilha e remova os importados nos Ajustes. Animações de até 30 segundos e arquivos de até 100 MB. Ao expandir a ilha em uma tela, os mascotes das outras telas permanecem no lugar. Veja a prévia do primeiro quadro antes de importar um mascote. Os cartões selecionados usam a mesma superfície neutra Liquid Glass dos ajustes de aparência. A barra de rolagem interna fica visível, e as bordas superior e inferior usam os mesmos efeitos de esmaecimento e escala da página de ajustes. Na rotação aleatória, Intervalo de troca fica logo abaixo de Modo do mascote, seguido da escolha do lado. Na rotação aleatória, Selecionar Todos muda para Desmarcar Todos quando todos os pets estão selecionados. Esvaziar a seleção oculta o pet até você selecionar um novamente.',
        detail: 'Prévia e rotação aleatória · Importar imagens e vídeos · Remover mascotes personalizados',
      },
      lockScreen: {
        title: 'Informações da tela bloqueada',
        description:
          "Mostre opcionalmente data, estado e reprodução na tela bloqueada do macOS.",
        detail: "Ativação opcional · Não rouba o foco",
      },
      agentChat: {
        title: "Luma · Chat de agente",
        description: "Plug-in oficial desativado por padrão. Ative em Ajustes → Plug-ins e abra pela página Luma na Ilha Dinâmica ou pela Paleta de Comandos. As ferramentas rodam automaticamente com linha do tempo expansível para entradas e resultados; quando uma tarefa exigir controle da mesa, `operate_mac` aciona o Glider automaticamente se ele estiver ativado e configurado, conforme as permissões da conversa e ajuste por conversa o esforço de raciocínio (ou desativado), o tamanho de contexto e 3 modos de permissão (Perguntar sempre / Aprovar automaticamente / Acesso total). Clique com o botão direito para renomear, agrupar por pasta do Finder ou arquivar; restaure ou exclua em “Conversas arquivadas”. Feito 100% em Swift HTTP próprio, com modelos locais, 4 protocolos remotos (Compatível com OpenAI, OpenAI Responses, Compatível com Anthropic, Compatível com Gemini) em um editor no estilo Magpie (detecção de protocolo, modelo de teste, teste por modelo, lista multimodelo, ícone personalizado/obtido, mostrar/ocultar chave de API e janela de contexto detectada), além dos gateways locais CC Switch (15721) e magpie (3425) sem copiar credenciais. As automações (tarefas agendadas) ficam acessíveis pela barra lateral do Luma: agendamento único, por intervalo (a cada N minutos), diário e semanal, com modelo, modo de permissão e opção ativar/desativar por tarefa, “Executar agora” e histórico em conversa dedicada (salvo em `Luma/sessions.sqlite`). Selecione o texto de uma mensagem para comentar ou responder, crie uma ramificação a partir de uma etapa e cole ou anexe imagens e arquivos. O atalho de nova conversa (padrão: ⌃⇧N) expande a Ilha Dinâmica e abre a nova conversa no Luma. Escolha o modelo abaixo do campo de texto. Use o + à esquerda para anexos, Captura de app e Escolher captura (seletor com encaixe no estilo Glider), e o microfone ao lado de Enviar para ditar (⌘D). Atalhos padrão para Captura de app: pressione U três vezes para o Luma e R três vezes para o Orbit. Regrave-os nos ajustes do Luma ou do Orbit (uma única tecla comum dispara com três toques, uma única tecla modificadora com dois toques e uma combinação de teclas ao pressionar; atalhos de tecla única exigem Monitoramento de Entrada e as teclas pressionadas continuam sendo digitadas no app em primeiro plano). As capturas exigem Gravação de Tela e o texto de Acessibilidade exige Acessibilidade. O campo cresce de 1 a 5 linhas e depois permite rolar o texto dentro dele. Traz uma linha do tempo ao vivo de raciocínio e execução inspirada no nanobot (raciocínio em streaming, trilho vertical, duração por etapa e cartões expansíveis de pensamento e entrada/saída de ferramentas no SQLite).",
        detail: "As conversas e os arquivos ficam neste Mac.",
      },
      orbit: {
        title: "Orbit · Assistentes de mesa (nome provisório)",
        description: "Extensão oficial desativada por padrão. Ative em Ajustes → Extensões e abra o Orbit na Dynamic Island para criar bots com modelos oficiais (official.json offline) ou de terceiros (third-party.json). Cada bot mantém uma conversa contínua, “Memória de longo prazo” editável (também atualizável via `update_memory`) e avatar integrado ou imagem/GIF personalizado (anima ao trabalhar, descansa ao arquivar, respeita Reduzir movimento), além de voz, rascunhos de reunião, anexos, Captura de app / Escolher captura (seletor com encaixe no estilo Glider; padrão: pressione U três vezes para o Luma e R três vezes para o Orbit; configurável nos ajustes do Luma ou do Orbit, em que uma única tecla comum dispara com três toques e uma única tecla modificadora dispara com dois toques com Monitoramento de Entrada enquanto as teclas continuam sendo digitadas no app em primeiro plano, e uma combinação dispara ao pressionar; aplicam-se as permissões Gravação de Tela e Acessibilidade) e tarefas agendadas. Salvo localmente em SQLite em Orbit/bots.sqlite, separado do Luma. Cada bot oferece esforço de raciocínio, janela de contexto e 3 níveis de permissão, chamando `operate_mac` automaticamente via Glider quando ativo e configurado ou Computer Use integrado quando o Glider está desligado. Inclui ajustes do Orbit para o atalho de Captura de app, criação/gestão/delegação de bots, habilidades compartilhadas, duplicar/ocultar, @ e ⌘K. A memória agora usa um sistema de 3 camadas (Memória do Bot, Memória compartilhada e Registro diário) com `manage_memory`, memória automática, deduplicação, retenção de 30 dias, citações com esquecimento em um clique e Modo privado.",
        detail: "Gerencie bots, memória de longo prazo, avatares GIF, voz e tarefas agendadas na Dynamic Island.",
      },
      localPlugins: {
        title: "Catálogo de plug-ins",
        description: "Em Ajustes → Plug-ins, pesquise links oficiais e de terceiros por nome, ID ou URL. Importe uma pasta ou um ZIP. Use Testar para ver a mensagem do manifesto ou Excluir para remover o registro local. Na mesma página, ative o plug-in oficial Glider (nome provisório, desativado por padrão) para orientar ou controlar o Mac por voz ou texto com um modelo compatível com imagens. O modelo recebe imagens apenas da janela de destino. Ações sensíveis pausam para confirmação. Por padrão, use ⌃⇧A para voz, ⌃⇧B para texto e ⌃⇧C para selecionar um alvo. O campo de texto fica centralizado abaixo da Ilha Dinâmica. O campo de texto prevê a próxima ação a partir do contexto local e do histórico; pressione Tab para preenchê-lo. Em um Mac com chip da Apple e macOS 27 ou posterior, baixe o Qwen3-VL 2B em Ajustes → Glider. A página Início da Ilha Dinâmica mostra um cartão de progresso para cada download. O Glider abre o app indicado e verifica a imagem e os controles de acessibilidade da janela de destino antes de cada etapa. Confira o status do Glider em Info de IA → Executar a tarefa. Esc só fecha o Glider e interrompe a tarefa quando o painel do Glider tem foco do teclado. Plug-ins ativados com configurações aparecem em um grupo Plug-ins abaixo de Outros. Em “Aprovação de ações”, escolha “Aprovação inteligente” (padrão) ou “Agir diretamente”. “Mostrar cursor de ação” (`showCursor`) fica ativado por padrão e indica o alvo. O indicador fica fora das capturas e desaparece ao parar a tarefa, pressionar Esc ou iniciar a entrada segura. Em apps compatíveis, o Glider pode agir em segundo plano. Ele envia comandos de entrada somente ao destino verificado, sem mover o ponteiro do mouse. Se não puder verificar o destino, ele para. Nos ajustes do Glider, clique em “Importar skill” e escolha um arquivo (`.md`/`.markdown`/`.txt`) ou uma pasta. Você pode ativar, desativar ou excluir cada skill separadamente. Use `apps` no cabeçalho YAML opcional para listar nomes ou IDs de pacote dos apps. Se ficar em branco, a skill vale para todos os apps. As skills servem apenas como dicas. As regras de segurança, privacidade e confirmação continuam em vigor. Os comandos de voz aguardam uma breve pausa para concluir a transcrição antes do envio e continuam ouvindo o próximo comando após o término até você parar ou fechar o Glider. Selecione um alvo e digite “click here 10 times” ou “keep clicking here”. Durante os cliques, dê outra instrução ou use “pause”, “resume” ou “stop”. Se começar por voz, o Glider continuará ouvindo durante os cliques. Clique no microfone para encerrar a escuta. Plug-ins de terceiros vinculados a repositórios GitHub, Gitee, GitLab, Codeberg, Bitbucket ou GitCode exibem um botão Star ao lado das ações para abrir o link do repositório. Nos ajustes do Glider, adicione pacotes .app em “Apps bloqueados” para impedir que o Glider os capture, abra ou controle (correspondência pelo Bundle ID sem diferenciar maiúsculas de minúsculas).",
        detail: "Código-fonte · Licenças · Importação local",
      },
      recommendedTools: {
        title: 'Apps recomendados',
        description:
          'Descubra OpenScreen para gravar e editar vídeos, DockDoor para prévias de janelas e alternância de apps, Zshell como terminal nativo do macOS, CC Switch para configuração e proxies de ferramentas de código com IA, e Magpie para agregação de contas de IA e roteamento local. Esses apps de terceiros são instalados separadamente.',
        detail: 'Descubra ferramentas para o desktop · Apps de terceiros · Instalação separada',
      },
      commandPalette: {
        title: 'Paleta de comandos',
        description:
          "Pesquise pelo teclado módulos da ilha, opções, ajustes e ferramentas para abrir o destino ou alternar um recurso na hora. Aceita buscas em qualquer idioma compatível, além de pinyin chinês completo e iniciais. Ative Atalhos da Apple em Outros para executar atalhos existentes neste Mac, ou envie prompts a um perfil de login importado da CLI de IA e veja a resposta na própria paleta. A Paleta de comandos fica ativada por padrão. Seu interruptor está em Ajustes → Recursos → Janela. Configure o atalho e Atalhos da Apple em Ajustes → Informações → Outros, a última página do grupo Informações. As escolhas e os atalhos salvos são mantidos. Abre com ⇧⌘S por padrão ou com outro atalho global configurado. A paleta segue o ajuste de vidro fosco ou Liquid Glass da ilha, com a parte superior preta e a inferior translúcida.",
        detail: 'Busca multilíngue e pinyin · Atalhos da Apple e CLI de IA · ⇧⌘S por padrão',
      },
    },
  },
  ai: {
    eyebrow: "FLUXO DE IA",
    title: "Acompanhe tarefas de IA, <span>uso e cotas.</span>",
    lede:
      "Veja tarefas por aplicativo, uso de modelos por data e cotas restantes das suas contas.",
    summaryMono: "TAREFAS / USO / COTAS",
    summaryLede: "Tarefas de IA, uso e cotas em um só lugar.",
    toolsHeading: 'Ferramentas de IA compatíveis',
    toolsLede: "Detecta tarefas de CLIs, aplicativos de desktop e IDEs compatíveis.",
    toolsAriaLabel: 'Ferramentas de IA compatíveis',
    boundariesHeading: "Privacidade",
    privacyPoints: [
      "O estado das tarefas e o uso ficam no seu Mac",
      "Prompts e respostas não são lidos",
      "Conversas não são enviadas",
    ],
    bridgeHeading: 'Conecte suas próprias tarefas',
    bridgeLede: "Use zislactl para mostrar scripts e tarefas de compilação na barra de status.",
    zislactlTaskTitle: 'Build e publicação',
    copyZislactlAriaLabel: 'Copiar o comando zislactl',
  },
  flow: {
    eyebrow: 'RITMO DE INTERAÇÃO',
    title: 'Suba, <span>olhe e deixe passar.</span>',
    lede: 'Nunca rouba o foco e se recolhe quando você termina de olhar.',
    ariaLabel: 'Ritmo de interação no topo',
    summaryMono: 'BARRA DE STATUS / 3 PASSOS',
    summaryLede: 'Expande quando você precisa e se recolhe quando termina.',
    summaryNote: 'É acionada pela posição do cursor, não ocupa espaço vazia e nunca rouba o foco.',
    steps: {
      trigger: {
        phase: 'Acionar',
        title: 'Mova o cursor para o centro superior',
        desc: "Funciona em telas com notch e monitores externos.",
      },
      review: {
        phase: 'Revisar',
        title: 'Veja o estado atual de relance',
        desc: 'Mídia, arquivos, IA, agenda e ferramentas do sistema ficam no mesmo lugar.',
      },
      dismiss: {
        phase: 'Fechar',
        title: 'Volte ao que estava fazendo',
        desc: 'Afaste o cursor e ela se recolhe; expandir nunca ativa o app nem toma o foco.',
      },
    },
  },
  help: {
    "title": "Comece a usar o zisla",
    "lede": "Escolha uma tarefa e siga o acesso, as etapas, as permissões e o destino. Estes recursos refletem o código-fonte atual, incluindo implementações ainda não lançadas. Consulte as notas da versão instalada para verificar a disponibilidade.",
    "labels": {
      "entry": "Acesso",
      "shortcuts": "Atalhos",
      "permissions": "Permissões",
      "output": "Resultado e armazenamento"
    },
    "guides": {
      "command-palette": {
        "title": "Paleta de comandos",
        "summary": "Pesquise pelo teclado módulos da ilha, opções, ajustes e ferramentas.",
        "entry": "A Paleta de comandos fica ativada por padrão. Seu interruptor está em Ajustes → Recursos → Janela. Configure o atalho e Atalhos da Apple em Ajustes → Informações → Outros, a última página do grupo Informações. As escolhas e os atalhos salvos são mantidos.",
        "steps": [
          "Abra a paleta e digite o nome ou parte dele. Escolha o resultado para abrir o destino ou alterar a opção. Pesquise em qualquer idioma compatível ou use pinyin chinês, como baochiliangping, bao chi liang ping ou as iniciais bclp. Clique em × para limpar a busca e ver a lista completa. O botão × continua visível quando a busca está vazia. Depois de limpar, o foco permanece no campo de busca.",
          "A paleta segue o ajuste de vidro fosco ou Liquid Glass da ilha, com a parte superior preta e a inferior translúcida. Para incluir a paleta aberta em uma captura, pressione o atalho de captura do Zisla e arraste para selecionar a área da paleta.",
          "Em Ajustes → Informações → Outros, ative Atalhos da Apple para listar os atalhos existentes neste Mac. Escolha um atalho para executá-lo.",
          "Escolha um perfil de login importado para a CLI de IA, digite uma solicitação e selecione Executar. A CLI precisa estar disponível e o acompanhamento de progresso e uso da IA deve estar ligado."
        ],
        "shortcuts": "O atalho padrão é ⇧⌘S. Você pode registrar outro atalho global, como ⌘K. Pressione este atalho novamente ou pressione Esc para fechar a paleta de comandos. Use ↑ e ↓ para navegar e Return para selecionar.",
        "permissions": "Os Atalhos da Apple e a CLI de IA configurada aplicam suas próprias permissões e exigências de login.",
        "output": "O macOS executa o atalho selecionado. As respostas da CLI aparecem na paleta."
      },
      "clipboard": {
        "title": "Reutilize o que copiou",
        "summary": "Encontre um item ou escolha uma ação após copiar.",
        "entry": "Ilha → Área de transferência; Ajustes → Ações rápidas.",
        "steps": [
          "Ative o histórico ou as ações rápidas e copie um texto ou link de exemplo.",
          "Abra a área de transferência, filtre ou pesquise e clique duas vezes no conteúdo de um item para copiá-lo. Ao carregar mais entradas, a barra de rolagem fica sobre a lista sem reservar uma coluna vazia. Ao mudar de página, a lista volta ao topo. Excluir uma entrada faz com que ela desapareça gradualmente; com Reduzir Movimento, ela some imediatamente.",
          "Copie uma imagem de exemplo com texto legível, aguarde o reconhecimento local em segundo plano e pesquise uma palavra da imagem para encontrar o original.",
          "Clique com o botão direito na imagem para reconhecer ou copiar seu texto; cancele durante o reconhecimento se necessário. O reconhecimento em segundo plano não copia o texto automaticamente.",
          "Cole no aplicativo de destino; para uma nova cópia, escolha a próxima ação na janela rápida.",
          "Escolha o buscador em Ajustes → Ações rápidas → Buscador. Quando a região do macOS é China continental, o buscador padrão é Busca Yuanbao. Nas outras regiões, é o Google. As atualizações mantêm a escolha salva.",
          "Em Ajustes → Ações rápidas, ative «Correspondência de Notas Rápidas e área de transferência» e defina a Prioridade de correspondência (Notas Rápidas primeiro ou Área de transferência primeiro). Copiar uma palavra-chave mostra a primeira entrada correspondente (excluindo texto idêntico); confirmar copia o conteúdo para a área de transferência para colar manualmente.",
          "Após copiar um comando de shell, escolha “Executar em primeiro plano” para executá-lo no Terminal ou iTerm, ou “Executar em segundo plano” para execução silenciosa. Copiar não executa o comando. A execução em primeiro plano pode solicitar permissão de Automação."
        ],
        "shortcuts": "Command+1…9 e Command+0 seguem a ordem das ações. Novas configurações também usam Command+N para a primeira; Command+Delete fecha. Atalhos salvos ou apagados são mantidos.",
        "permissions": "Histórico e reconhecimento são locais. Modificadores/botões do mouse usam Monitoramento de Entrada; o gesto opcional de cópia usa Acessibilidade. Tradução usa o serviço escolhido.",
        "output": "Histórico nos dados locais. Salvar texto/imagem usa Ajustes → Local de salvamento → Ações rápidas; novo padrão: ~/Downloads/quick."
      },
      "clipboard-paste-queue": {
        "title": "Colagem em sequência",
        "summary": "Reúna textos, imagens e arquivos, inclusive cópias repetidas, e cole um item por vez na ordem em que os copiou. A colagem em sequência vem desativada. Ao encerrar a coleta e após cada colagem, a Ilha Dinâmica mostra uma prévia do próximo item e quantos ainda restam.",
        "entry": "Ative a Colagem em sequência em Ajustes → Recursos → Mídia e arquivos. Personalize os atalhos em Ajustes → Informações → Outros.",
        "steps": [
          "Pressione uma vez o atalho “Iniciar ou parar a coleta” ou escolha “Iniciar Coleta” no ícone do zisla na barra de menus.",
          "Copie os itens na ordem desejada e pressione o mesmo atalho novamente ou conclua a coleta pela barra de menus. A Ilha Dinâmica avisa quando a coleta começa ou termina e a cada item adicionado à fila.",
          "Coloque o foco em um destino que aceite colagem e escolha “Colar Próximo Item” na barra de menus ou pressione seu atalho uma vez por item. Use a barra de menus ou o atalho de “Limpar Fila” para limpar os itens restantes."
        ],
        "shortcuts": "Os atalhos padrão são ⌃⇧⌘D para “Iniciar ou parar a coleta”, ⌃⇧⌘P para “Colar Próximo Item” e ⌃⇧⌘R para “Limpar Fila”. Cada atalho exige Control, Shift, Command e uma letra disponível, e pode ser limpo a qualquer momento. Atalhos inválidos, conflitantes ou indisponíveis são limpos automaticamente e exibem um aviso na Ilha Dinâmica. Command+V continua sendo o atalho do sistema para colar.",
        "permissions": "Para colar, conceda acesso de Acessibilidade no macOS. Command+V cola no campo atual, incluindo campos de senha e editores personalizados. A coleta ignora apps de origem excluídos nas Ações rápidas e cópias marcadas como privadas ou temporárias.",
        "output": "As Ações rápidas para conteúdo copiado ficam pausadas durante a coleta e voltam na primeira cópia após o término. A fila fica na memória e é esvaziada ao desativar a função. Se o destino ou a área de transferência mudar antes do envio, ou se o envio falhar, o item fica disponível para nova tentativa. Uma cópia mais recente é mantida. Cópias sobrescritas entre duas verificações não podem ser recuperadas."
      },
      "capture": {
        "title": "Capture e edite a tela",
        "summary": "Edite uma captura ou gravação e exporte o resultado.",
        "entry": "Barra de menus → Captura/Gravação; Ajustes → Gravação → Estúdio.",
        "steps": [
          "Capture uma região ou janela e edite, copie, salve ou guarde na prateleira. As setas usam o estilo “Afunilado” por padrão. O seletor de estilo mostra “Afunilado” à esquerda e “Linha” à direita. Os resultados do reconhecimento de texto deixam espaço abaixo do ícone e dos dois lados, e quebram linhas longas. A janela tem uma altura máxima; resultados longos podem ser rolados verticalmente dentro dela. A cópia preserva o texto completo. O ícone do resultado tem cantos arredondados. As bordas de rolagem dos resultados do reconhecimento e dos ajustes ficam desfocadas gradualmente; ao chegar ao início ou ao fim, a primeira ou a última linha fica nítida. As listas de e-mails e notas e os editores de notas da Ilha Dinâmica usam as mesmas bordas suaves de rolagem. O texto desfocado também desaparece suavemente no fundo, sem uma linha divisória visível ou corte abrupto. A transição é mais ampla nos editores de notas e também cobre o topo de cada página da Ilha Dinâmica e os dois painéis de ajustes. As janelas de resultados do reconhecimento de texto abrem no centro da área útil da tela atual. O alinhamento de capturas com janelas também inclui a janela de ajustes do zisla.",
          "A opção “Manter capturas guardadas editáveis” vem ativada por padrão. Escolha “Continuar editando” no cartão da captura na prateleira. “Aplicar edições” atualiza o mesmo item e mantém o editor aberto. Quando o ajuste está ativado, a imagem original e as anotações ficam neste Mac. Excluir a captura guardada também exclui esses dados. A cópia e a exportação usam o PNG final. Ao desativar o ajuste, novas capturas são guardadas apenas em PNG. Os originais já guardados são mantidos. Use “Conta-gotas” para capturar uma cor e copiar seu código HEX. A Ilha Dinâmica mostra “Copiado para a área de transferência” após a cópia da imagem ou da cor.",
          "Escolha tela, janela ou região e ative só as fontes de áudio/câmera necessárias. Ative “Gravar a Ilha Dinâmica do Zisla” nos ajustes ou na barra de captura para incluir a ilha em gravações de tela e região.",
          "Abra o teleprompter na barra de gravação e digite ou cole o roteiro. Arraste a alça superior para mover e as bordas para redimensionar. Passe o ponteiro sobre ele para ajustar a velocidade, o tamanho da fonte, o espaçamento entre linhas e a opacidade do texto e do fundo, centralizar ou espelhar o texto na horizontal. Por padrão, o painel fica fora da gravação. Marque “Gravar o teleprompter” antes de começar para incluí-lo nesta gravação de tela ou região.",
          "Pare, edite e visualize no estúdio, depois exporte o formato escolhido.",
          "Depois de fixar uma imagem, inicie outra captura e passe o ponteiro sobre a imagem fixada para ajustar a seleção à janela dela.",
          "No editor de capturas ou imagens, escolha Retângulo ou Marca-texto. Pressione Control+C para ativar ou desativar Seleção inteligente de regiões. Passe o ponteiro sobre textos, links ou áreas retangulares detectados neste Mac para ver a prévia. Clique em um resultado. Arraste de uma linha de texto para outra para acompanhar as quebras de linha. Sem uma seleção de texto, você pode desenhar um retângulo manualmente. Nas opções de Retângulo, Raio dos cantos fica na mesma linha de cor e espessura. Os cantos são retos por padrão. A forma é preservada ao exportar PNG e ao guardar para editar depois. Após selecionar texto com a seleção inteligente, arraste as duas alças nas extremidades para ajustar o intervalo; elas se encaixam nos limites do texto. Retângulos e elipses têm borda vermelha e preenchimento transparente por padrão. Selecione a borda ou o preenchimento e use uma cor predefinida, a paleta ou o conta-gotas. Você também pode ajustar o raio arrastando a alça diretamente no retângulo selecionado. Você pode girar elipses pela alça de rotação. Ao selecionar uma seta, o controle de espessura mostra o valor atual e aplica as alterações imediatamente.",
          "Abra “Desfoque” na barra de ferramentas do editor de capturas e escolha “Ocultação inteligente”. A busca começa imediatamente. Se não houver correspondências, “Ocultação inteligente” continua selecionada e a captura permanece inalterada. Filtre os resultados em Categorias à direita. Você pode mover ou excluir cada área separadamente. Selecione e-mail, telefone, endereço IP, endereço da Web, cartão de pagamento ou chave de acesso. Escolha Desfoque ou Mosaico e ajuste a intensidade. A análise rápida de texto roda neste Mac e somente quando você a inicia. O reconhecimento pode não encontrar algum conteúdo; confira cada marca antes de compartilhar. Copiar e exportar usam a imagem processada. Quando as capturas guardadas podem ser editadas, a imagem original e as anotações ficam neste Mac. O mosaico substitui a área coberta por blocos sintéticos opacos, sem amostrar os pixels originais."
        ],
        "shortcuts": "Control+1 captura; Control+2 captura longa. Control+Shift+1/2/3 gravam tela/janela/região; Control+Shift+6 abre o estúdio. Ajustáveis nas configurações. Ao selecionar uma captura de tela, aponte para uma cor e pressione C para copiar seu valor HEX; o indicador de cor mostra o atalho. Após a cópia, “Copiado” substitui a dica por alguns instantes; depois, ela reaparece. Na linha do tempo do estúdio, Delete/Forward Delete/Command+Delete exclui os clipes selecionados; Command+A seleciona tudo, Command+C copia, Command+X recorta, Command+V cola, Command+Z desfaz e Command+Shift+Z refaz. Command+S salva o projeto. Quando um campo de texto está em foco, os atalhos de edição atuam no texto. Clique com Command para alternar a seleção de um clipe.",
        "permissions": "Gravação de Tela necessária. Microfone e câmera precisam de suas permissões, inclusive a prévia da câmera.",
        "output": "Novos padrões: ~/Downloads/picture para capturas e ~/Downloads/video para gravações/projetos. Pastas independentes. Alguns formatos precisam de FFmpeg. A exportação MP4 é concluída mesmo quando o áudio termina antes do vídeo, mantendo toda a duração editada e os intervalos de silêncio."
      },
      "shelf": {
        "title": "Passe arquivos pela prateleira",
        "summary": "Deixe arquivos prontos sem copiar os originais.",
        "entry": "Ilha → Prateleira; arraste até o alvo superior.",
        "steps": [
          "Arraste um arquivo de exemplo para cima ou agite ao arrastar se o gesto estiver ativo.",
          "Abra a prateleira e escolha uma categoria ou os itens necessários.",
          "Arraste ao destino, mostre no Finder ou compartilhe; capturas guardadas podem ser salvas como PNG.",
          "Selecione arquivos ou pastas e escolha a compactação ZIP no menu de contexto; o arquivo volta à prateleira.",
          "Selecione imagens da prateleira e escolha redimensionar ou converter o formato; execute as ferramentas de imagem e os resultados concluídos voltam à prateleira.",
          "Selecione imagens, vídeo ou áudio e importe para a biblioteca do estúdio de gravação; o projeto e a linha do tempo atuais são mantidos.",
          "Transferência pela rede local fica ativada por padrão. Você pode desativá-la em Ajustes → Informações → Outros → Prateleira. Na bandeja, clique com o botão direito em um arquivo, pasta ou captura guardada. Após selecionar vários itens, abra Ações. Escolha Transferência pela rede local, digite a validade do link, de 1 a 60 minutos (10 por padrão) e clique em Iniciar compartilhamento. A janela de compartilhamento abre centralizada na tela em que está o ponteiro e permanece centralizada quando o conteúdo muda de tamanho.",
          "Clique em Copiar link para compartilhar o endereço. Em um iPhone, dispositivo Android ou PC Windows na mesma rede local de confiança, escaneie o código QR ou abra o link copiado no navegador e clique em Baixar. Pastas e seleções múltiplas são baixadas como ZIP.",
          "Você pode reutilizar o link até ele expirar. Se um dos dispositivos perder a conexão com a rede local, o link fica inacessível. Se os dispositivos se reconectarem à mesma rede antes do vencimento e o Mac mantiver seu endereço, o link pode voltar a funcionar. Clique no botão de fechar na barra de título, pressione Esc ou desative o recurso para revogar o link. Os arquivos são enviados por HTTP sem criptografia.",
          "Clique em “Esvaziar a prateleira” na barra de ferramentas e confirme para remover todos os itens. Os arquivos originais permanecem no Finder.",
          "As Predefinições de soltar arquivos vêm ativadas. Configure-as em Ajustes → Informações → Outros → Prateleira. Dê um nome e escolha copiar para pasta, mover para pasta, mover para o lixo, ZIP, conversão de imagens, redimensionamento de imagens, conversão de áudio ou Transferência pela rede local. Escolha uma pasta de destino para as operações que geram arquivos. Solte os arquivos na predefinição da prateleira ou da janela que aparece ao sacudir o ponteiro, ou selecione arquivos na prateleira e clique na predefinição. Mover e Lixo aceitam apenas arquivos originais. A operação de mover para o lixo pede confirmação. As referências da prateleira são removidas após uma movimentação bem-sucedida. As imagens são reduzidas proporcionalmente ao lado mais longo escolhido, imagens pequenas mantêm o tamanho e o resultado é salvo em PNG. O áudio é convertido para o formato escolhido, M4A por padrão. Transferência pela rede local abre a janela de compartilhamento. Clique em Iniciar compartilhamento para criar o link. Os arquivos de destino existentes são preservados e os novos nomes recebem números. A conversão e o redimensionamento de imagens exigem libvips em Componentes de dependência. A conversão de áudio exige FFmpeg e ffprobe."
        ],
        "shortcuts": "Arraste com o ponteiro. Agitar para soltar é configurável separadamente; não exige atalho fixo.",
        "permissions": "O seletor e os marcadores seguros permitem acesso aos arquivos escolhidos. Capturas exigem Gravação de Tela.",
        "output": "As referências da prateleira e as capturas guardadas são salvas localmente. As predefinições usam o destino escolhido. Mover altera o local do arquivo original e Lixo move os originais para o lixo. Os ZIP do menu de contexto e os resultados concluídos das ferramentas de imagem voltam à prateleira. A mídia importada entra na biblioteca do projeto de gravação."
      },
      "weather": {
        "title": "Ver os dados meteorológicos mais completos",
        "summary": "Consulte sua localização ou locais salvos e preencha lacunas com outras fontes.",
        "entry": "Ilha → Agenda; Ajustes → Clima.",
        "steps": [
          "Ative Clima em Ajustes → Recursos; pesquise e salve outros lugares nos ajustes do clima.",
          "Abra a Agenda ou atualize o clima. Se faltarem informações, outras fontes complementam o resultado mais completo.",
          "Se as fontes adicionais estiverem indisponíveis, mantenha os dados disponíveis e oculte as métricas ausentes.",
          "Consulte os links abaixo da lista do clima para identificar as fontes usadas; alertas oficiais são obtidos separadamente."
        ],
        "shortcuts": "Use o botão de atualização na Agenda; não há atalho global fixo.",
        "permissions": "A localização atual precisa de permissão de localização; lugares adicionados manualmente não. Clima e alertas usam a rede.",
        "output": "O clima fica na memória e os locais salvos permanecem no dispositivo. Dados parciais são exibidos quando não podem ser completados; previsões com mais de uma hora são ocultadas."
      },
      "meeting": {
        "title": "Entre em uma reunião e guarde notas",
        "summary": "Vincule a reunião do calendário a uma nota de contexto.",
        "entry": "Ilha → Agenda; ative calendário e notas de contexto nos Ajustes.",
        "steps": [
          "Crie ou abra um evento com link de reunião compatível e horários válidos de início/fim.",
          "Clique em Entrar; a contagem aparece 10 minutos antes.",
          "Crie, salve ou vincule uma nota pelo evento e reabra na agenda ou prateleira."
        ],
        "shortcuts": "Entrar e notas são botões. Em outros locais, segure a tecla configurada e agite; o padrão é Command.",
        "permissions": "Acesso ao calendário necessário. Notas de janela podem precisar de Acessibilidade; capturas anexas exigem Gravação de Tela.",
        "output": "Notas de reunião ficam na prateleira local. Notas rápidas é um recurso separado que usa Notas da Apple."
      },
      "ai": {
        "title": "Conecte IA e consulte cotas",
        "summary": "Acompanhe tarefas, uso registrado e cotas da conta.",
        "entry": "Ajustes → IA; ilha → Monitor de IA.",
        "steps": [
          "Ajustes → AI → Monitoramento de atividade e uso lista apenas agentes detectados e lê seus caminhos locais existentes. Cada controle regula a coleta de atividade e tokens do provedor; as cotas das contas são configuradas separadamente. Desativar o monitoramento de IA interrompe seu trabalho em segundo plano.",
          "Os controles de cota podem ser alterados mesmo sem credenciais. O status do provedor informa se é necessário entrar ou usar uma conta conectada para cobrança. Instale o aplicativo ou a CLI antes de ativar o monitoramento. Salve os Cookies do site antes de ativar a cota correspondente. O monitoramento e a exibição de Gemini e Claude/GPT no Antigravity continuam separados. Para o Gemini App, salve o Cookie de gemini.google.com/usage de qualquer conta Google que deseja monitorar; o Gemini CLI é independente. Delta e Zed compartilham o orçamento dos modelos hospedados. Em “Zed / Delta”, salve o Cookie de dashboard.zed.dev da conta que você usa no Delta. O novo Cookie substitui o anterior e define a conta monitorada no Zed e no Delta. Com o monitoramento de cotas desativado, os Ajustes mostram o estado de login detectado. GPT e Codex usam o proxy de Ajustes → Rede quando ele está ativado. Cursor aparece como Grok Build e mantém as configurações existentes. Instale ou atualize a Antigravity CLI (agy) separadamente da Gemini CLI. Consulte a cota do agy em Antigravity. O Copilot CLI e o Qoder podem usar as sessões locais. Clique no ícone de chave para autorizar o acesso à conta ou região selecionada. O Antigravity.app tem prioridade sobre o Gemini.app quando ambos estão em execução, recorrendo ao Gemini.app ou à CLI agy apenas se o Antigravity.app estiver indisponível. As cotas mensais de terceiros do Google AI Ultra conectadas aparecem separadamente como OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini e fx · Gemini (ícone de chave para autorizar o Keychain do fx); Amp · Gemini não possui endpoint local verificado. As conversas ativas do Antigravity (conversation_summaries.db, agrupando subagentes ativos ao chat raiz) e as sessões do OpenCode v2 (session_v2) são monitoradas diretamente em bancos SQLite locais somente leitura.",
          "Confira coleta, redefinição e aviso de cota; veja o histórico ou exporte .xlsx. Na mesma linha do Qoder, marque “Internacional” e “China” separadamente. O título, o campo de entrada e as ações de cada credencial de site ficam na mesma linha. Durante a rolagem, as linhas expandidas diminuem um pouco na borda superior e aumentam na inferior. “Reduzir Movimento” desativa esse efeito.",
          "O monitoramento de IA mostra os bots do Rakazo Desktop em execução. O Zisla importa para Pi o histórico de tokens da instalação nativa mesmo com o aplicativo fechado. O Grok Build importa turnos concluídos de ~/.grok/sessions. As datas e os modelos originais são preservados, sem duplicar o uso em novas varreduras.",
          "Os cartões de status enviados pelo zislactl aparecem diretamente na aba Início da ilha, com uma ação rápida opcional. Use card-update para atualizar o cartão com o mesmo ID, card-list para listar os cartões ativos e card-remove para remover um cartão. O cartão continua visível até expirar ou ser removido.",
          "Em Ajustes → AI → CLI e Skills, ative conforme necessário as atualizações automáticas dos CLIs instalados com suporte à verificação de versões. Em Skills, escolha os destinos e “Link simbólico” ou “Cópia de arquivos”; use “Sincronizar Skills Agora” para atualizar as cópias. Atualizações automáticas e destinos de sincronização ficam desativados em novas configurações. Os interruptores dos destinos de sincronização e dos Skills encontrados ficam no final de cada linha.",
          "Os destinos de sincronização de Skills abrangem o diretório de usuário padrão de cada Agent gerenciado e permanecem desativados por padrão. GLM Coding compartilha Claude Code (~/.claude/skills). Grok usa ~/.grok/skills; OpenCode usa ~/.config/opencode/skills; Pi usa ~/.pi/agent/skills.",
          "Os “Alertas de cota baixa” são temporários e fecham automaticamente. Para manter a cota visível, ative “Informações permanentes de cota” em Ajustes → AI. A opção está disponível para ilhas em posição personalizada e para Modo de recorte ou Posição da câmera com “Ilhas flutuantes no modo recolhido” ativado. A exibição permanente continua ativada quando as tarefas de IA terminam.",
          "A opção “Aprovação e resposta rápida de IA na ilha” (Ajustes → IA) fica desativada por padrão. Ao ativá-la, tarefas de IA em espera (`blocked`) exibem controles de Permitir, Recusar e resposta rápida que enfileiram respostas estruturadas localmente para hooks do `zislactl`, sem ler prompts nem corpos de resposta. Use response-poll com --consume para ler decisões na fila, response-wait --id <id> --timeout <1-3600> em um hook e response-clear para remover registros antigos."
        ],
        "shortcuts": "Use o monitor ou Ajustes; não há atalho global fixo. zislactl aceita os argumentos documentados.",
        "permissions": "A detecção local lê estado estruturado. Cotas consultam o provedor; edições IA opcionais usam o modelo ou CLI escolhido.",
        "output": "Tarefas/uso: ~/Library/Application Support/zisla/ai-state.sqlite. Cotas vêm do provedor, sem estimativas por token; dados ausentes continuam indisponíveis."
      },
      "orbit": {
        "title": "Orbit · Assistentes de mesa (nome provisório)",
        "summary": "Crie bots com conversa contínua, memória persistente, avatares de imagem/GIF, voz, anexos, tarefas agendadas e controle automático da mesa.",
        "entry": "Ative o Orbit em Ajustes → Plug-ins (desativado por padrão) e abra na Ilha Dinâmica ou pela Paleta de comandos.",
        "steps": [
          "Abra o editor de bots. O official.json incluído traz modelos oficiais offline com prévia da origem, avatar e instruções antes de salvar.",
          "Adicione caminhos relativos ou links HTTPS diretos para arquivos .md em ~/Library/Application Support/zisla/Orbit/bots/third-party.json e clique em Atualizar no editor. Arquivos .md remotos só carregam ao selecionar, sem redirecionamentos.",
          "Personalize nome, instruções, “Memória de longo prazo” e um avatar integrado ou imagem/GIF personalizado. O avatar anima ao trabalhar, dorme ao arquivar e respeita Reduzir movimento; a memória segue em cada mensagem e pode ser atualizada via `update_memory`.",
          "Preencha “Tarefa agendada” e horário, marque “Todos os dias” para repetir diariamente e mantenha o Zisla aberto. Arquivar pausa o agendamento.",
          "Use + para “Adicionar anexo” (imagens, PDF ou texto UTF-8), “Captura de app” (imagem da janela em primeiro plano e texto de Acessibilidade), “Escolher captura” (seletor com encaixe no estilo Glider), iniciar “Conversa por voz” (envia após pausa) ou gerar “Notas da reunião” (transcrição fica no rascunho).",
          "Escolha o modelo abaixo do campo de texto. Use o + à esquerda para anexos, Captura de app e Escolher captura (seletor com encaixe no estilo Glider), e o microfone ao lado de Enviar para ditar (⌘D). Atalhos padrão para Captura de app: pressione U três vezes para o Luma e R três vezes para o Orbit. Regrave-os nos ajustes do Luma ou do Orbit (uma única tecla comum dispara com três toques, uma única tecla modificadora com dois toques e uma combinação de teclas ao pressionar; atalhos de tecla única exigem Monitoramento de Entrada e as teclas pressionadas continuam sendo digitadas no app em primeiro plano). As capturas exigem Gravação de Tela e o texto de Acessibilidade exige Acessibilidade. O campo cresce de 1 a 5 linhas e depois permite rolar o texto dentro dele.",
          "Quando a tarefa exige controlar o Mac, o bot chama `operate_mac` automaticamente segundo seu modo de permissão: usando o Glider quando ativado e configurado, ou o Computer Use integrado com o modelo do bot quando o Glider está desativado.",
          "Modelos e controles: Luma e Orbit usam exclusivamente Swift HTTP próprio, com suporte a modelos locais e 4 protocolos remotos (Compatível com OpenAI, OpenAI Responses, Compatível com Anthropic, Compatível com Gemini). O editor estilo Magpie traz detecção de protocolo, modelo de teste, teste por modelo, lista multimodelo, ícone personalizado/obtido, mostrar/ocultar chave de API e detecção de janela de contexto; cada conversa permite ajustar esforço de raciocínio (ou desativado), contexto e 3 modos de permissão. Em “Gateway local”, selecione CC Switch (15721) ou magpie (3425), atualize a lista ou informe o modelo (sem copiar credenciais)."
        ],
        "shortcuts": "⌘D alterna Entrada de voz; ⌘N Novo bot; ⌘Return envia; Esc interrompe a geração.",
        "permissions": "Voz exige microfone e reconhecimento de fala. Captura de app, Escolher captura, Glider e Computer Use integrado (`operate_mac`) exigem Gravação de tela e Acessibilidade; atalhos de Captura de app de tecla única também exigem Monitoramento de Entrada. Mensagens, memória e anexos são enviados ao modelo selecionado.",
        "output": "Bots, conversas, avatares e memória ficam no SQLite local em ~/Library/Application Support/zisla/Orbit/bots.sqlite, separados de Luma/sessions.sqlite. Modelos personalizados ficam em ~/Library/Application Support/zisla/Orbit/bots/third-party.json. O Orbit não tem arquivo; Ajustes → Orbit configura o atalho de Captura de app e excluir um grupo move seus bots para Sem grupo."
      },
      "media-tools": {
        "title": "Processe imagens, áudio e PDF",
        "summary": "Use as ferramentas locais independentes com exemplos.",
        "entry": "Ajustes → Ferramentas de imagem / Áudio / PDF.",
        "steps": [
          "Adicione uma imagem, escolha operação e opções, execute e exporte o resultado ou ZIP.",
          "Selecione imagens da prateleira e escolha redimensionar ou converter o formato; execute as ferramentas de imagem e os resultados concluídos voltam à prateleira.",
          "Instale FFmpeg e ffprobe nos componentes, adicione áudio, escolha corte ou mixagem e selecione arquivo ou pasta de saída. Ao rolar pela lista, os rótulos e ícones diminuem no topo e aumentam na parte inferior.",
          "Adicione PDF na ordem necessária, execute e salve. Conversão de Office exige LibreOffice ou OpenOffice."
        ],
        "shortcuts": "Botões das ferramentas; sem atalho global fixo.",
        "permissions": "O seletor dá acesso aos arquivos e pastas escolhidos. Processamento local; instalar componentes faz downloads.",
        "output": "Novos padrões: imagens ~/Downloads/picture, PDF ~/Downloads/pdf, configuráveis separadamente. Áudio usa o diálogo de exportação."
      },
      "daily-briefing": {
        "title": "Crie um resumo diário",
        "summary": "Confira estatísticas antes de exportar PNG.",
        "entry": "Ajustes → Resumo diário.",
        "steps": [
          "Escolha modelo e estatísticas.",
          "Abra a prévia, confira dados disponíveis e escolha a pasta.",
          "Exporte hoje ou ative a exportação diária com horário."
        ],
        "shortcuts": "Botões de prévia e exportação; sem atalho fixo.",
        "permissions": "Ative os recursos de estatística correspondentes. Tempo de Uso pode precisar de Acesso Total ao Disco; cotas consultam o provedor.",
        "output": "PNG na pasta do resumo; novo padrão ~/Downloads/daily. Dados ausentes não viram zero medido."
      },
      "desktop": {
        "title": "Pré-visualize janelas e anote seu contexto",
        "summary": "Mude de janela e deixe uma nota para esse local.",
        "entry": "Ajustes → Prévia de janelas / Notas de contexto; Dock, Command+Tab e prateleira.",
        "steps": [
          "Ative prévias e permissões, passe sobre o app do Dock ou use Command+Tab e clique no cartão.",
          "Em uma página, janela ou mesa de exemplo, segure a tecla configurada e agite; escreva e salve a nota.",
          "Retorne ao local ou abra pela prateleira; adicione lembrete recorrente ou captura de janela se quiser."
        ],
        "shortcuts": "Command+Tab muda apps. Notas usam Command segurado por padrão, alterável nos Ajustes.",
        "permissions": "Prévias precisam de Acessibilidade e Gravação de Tela. Detectar janela usa Acessibilidade; capturas anexas Gravação de Tela.",
        "output": "Notas e capturas nos dados locais da prateleira em ~/Library/Application Support/zisla."
      },
      "timed-idle-sleep": {
        "title": "Mac e tela ativos com timer",
        "summary": "Mantenha a tela ligada e evite o repouso por inatividade ou com a tampa fechada durante o período escolhido.",
        "entry": "Ajustes → Recursos → Ferramentas e monitoramento",
        "steps": [
          "Ative “Ferramentas” para usar “Mac e tela ativos com timer”; não há um interruptor separado.",
          "Abra Ferramentas e clique em “Mac e tela ativos com timer”. Defina a duração e clique em “Iniciar”. A duração padrão é de 30 minutos.",
          "Consulte o tempo restante em Ferramentas. O timer mantém a tela ligada e evita o repouso por inatividade ou com a tampa fechada mesmo se você desativar “Manter Tela Acordada”. Clique em × para encerrar antes ou espere o timer terminar."
        ],
        "shortcuts": "Pressione Return em um campo de duração para iniciar.",
        "permissions": "Conceda a autorização de administrador se for solicitada. A tela integrada pode desligar quando a tampa estiver fechada.",
        "output": "O timer restaura o ajuste de repouso que alterou quando termina, quando você o cancela, quando desativa o recurso ou quando sai do zisla se “Manter Tela Acordada” estiver desativado. As outras solicitações de energia continuam ativas enquanto o app está aberto. “Manter Tela Acordada” pode deixar o ajuste de repouso do sistema desativado após a saída."
      },
      "desktop-pins": {
        "title": "Itens fixados na mesa",
        "summary": "Mantenha itens da prateleira, da área de transferência, das notas rápidas e do calendário na mesa.",
        "entry": "Ajustes → Recursos → Janela → Itens fixados na mesa",
        "steps": [
          "Clique com o botão direito em um item em “Prateleira”, “Histórico da área de transferência”, “Notas Rápidas” ou “Eventos do Calendário” e escolha “Fixar na mesa”.",
          "Arraste o cartão pelo cabeçalho. Arraste a alça no canto inferior direito ou uma borda do cartão para redimensioná-lo. As imagens mantêm as proporções originais. Arraste a prévia de um arquivo fixado para o Finder ou outro app. Selecione o texto no cartão e pressione Command+C para copiá-lo. Clique em um cartão para destacá-lo. Clique em uma área vazia da mesa para destacar todos os cartões. Se a transparência estiver ativada, ao voltar para a janela de um app, os cartões usam Liquid Glass no macOS 26 ou posterior e vidro fosco nas versões anteriores. As prévias resumidas mostram o início e o fim do texto. Clique no cartão e role dentro dele para ler o texto longo por completo. Escolha “Editar” para alterar o conteúdo completo.",
          "Escolha “Sempre em primeiro plano” para manter o cartão na frente das janelas dos apps. Escolha “Deixar de manter no topo” para devolvê-lo à mesa. Escolha “Fechar” para remover um cartão. Desative “Itens fixados na mesa” para ocultar todos os cartões. Reative a opção para restaurá-los."
        ],
        "shortcuts": "Ao editar texto em um cartão, pressione Command+S ou Command+Return para salvar ou Esc para cancelar. Copie com Command+C e cole com Command+V. Desfaça com Command+Z e refaça com Command+Shift+Z. Pressione Command+W para fechar o cartão.",
        "permissions": "Usa as permissões existentes dos apps Notas, Calendário e Lembretes.",
        "output": "Salvar as alterações de um cartão da área de transferência atualiza o cartão e adiciona um item ao histórico. As alterações em textos da prateleira, notas e itens do calendário são salvas no original. Imagens, vídeos e outros arquivos são somente leitura."
      },
      "playback": {
        "title": "Escolha reprodução e misture volumes",
        "summary": "Selecione saída e ajuste apps reproduzindo áudio.",
        "entry": "Área de mídia → Saída; Ajustes → Fonte de mídia; ilha → Mixer.",
        "steps": [
          "Reproduza áudio de exemplo e escolha uma saída disponível.",
          "Escolha fonte automática ou player preferido, defina o intervalo de avanço e retrocesso (5, 10, 15, 30, 60 s ou desativado; padrão 15 s) e teste os botões de reprodução e salto.",
          "No macOS 14.4+, abra o mixer, permita Gravação de Áudio do Sistema e ajuste ou silencie uma app."
        ],
        "shortcuts": "Botões e controles deslizantes; sem atalho fixo.",
        "permissions": "Mixer exige macOS 14.4+ e Gravação de Áudio do Sistema. Dispositivos dependem das conexões; Bluetooth pode precisar de permissão.",
        "output": "A saída é a escolha do sistema. Volumes por app são lembrados localmente; nenhum arquivo é exportado."
      },
      "system-av": {
        "title": "Controles de áudio e vídeo do sistema",
        "summary": "Ajuste o volume de saída e o brilho da tela lado a lado no mixer da ilha ou silencie o microfone padrão. Os alertas de uso da câmera e do microfone aparecem na ilha recolhida. Quando outro app usa o microfone enquanto ele está silenciado, a ilha mostra brevemente esse estado. Cada app mostra ícone, nome, controle de volume e botão de silenciar em uma linha. Monitores externos mostram o volume à esquerda e o brilho à direita na mesma linha.",
        "entry": "Ajustes → Ajustes de Áudio e Vídeo do Sistema",
        "steps": [
          "Os interruptores vêm ativados. Use «Ajustes → Recursos → Mixer de volume de apps» para ativar ou desativar o recurso inteiro. Nesta página, gerencie cada controle, inclusive o volume dos apps.",
          "Ative DDC/CI no menu do monitor externo. O mixer mostra apenas os controles de brilho e volume dos alto-falantes compatíveis com o monitor e a conexão.",
          "Em «Estilo de exibição», escolha «Recolhido» ou «Expandido Compacto» para o indicador de volume e brilho. A luz do teclado e o Caps Lock têm interruptores separados. Quando a ilha não pode mostrar o indicador, o macOS processa as teclas. Ao ajustar a iluminação do teclado, a ilha mostra o brilho. Requer um teclado cujo nível possa ser lido. Ao alternar Caps Lock, a ilha mostra o estado ativado ou desativado. Os indicadores de volume e brilho seguem a prioridade «Aviso temporário». Eles substituem temporariamente o conteúdo recolhido de menor prioridade na tela correspondente e o restauram ao terminar. Há suporte para o Modo de recorte e o Modo Dynamic Island."
        ],
        "shortcuts": "Pressione Control–Option–Command–X para silenciar ou reativar o microfone. Grave um novo atalho na mesma seção. Os atalhos salvos são preservados.",
        "permissions": "Trocar o indicador de volume e brilho exige Monitoramento de Entrada e Acessibilidade. Os indicadores do teclado usam Monitoramento de Entrada. O mixer por app usa Gravação de Áudio do Sistema. Confira as permissões e abra os Ajustes do Sistema em Ajustes → Permissões.",
        "output": "Os alertas leem apenas o estado de atividade. Um microfone vermelho riscado confirma que a entrada padrão está silenciada. Com o mixer aberto e o controle de silenciamento do microfone ativado, a permissão de microfone já concedida permite ver um medidor horizontal que acende conforme o volume da voz e mantém cinzas as marcas não alcançadas. A captura para ao fechar a página, desativar o controle, silenciar o microfone, bloquear a tela ou revogar a permissão. Nenhum áudio é salvo. O medidor preenche a largura disponível da linha com marcas estreitas. Use o ícone do microfone para silenciar ou reativar o som. O alerta de uso do microfone mostra um ícone branco à esquerda e apenas “Em uso” à direita, sem botão de fechar. Breves interrupções no estado de atividade não repetem o alerta. Quando a ilha está expandida, a confirmação de silenciar ou reativar o microfone aparece dentro dela. O indicador do microfone mostra o estado da entrada: desligada quando silenciada e ligada quando reativada."
      }
    },
    "workflowsTitle": "Demonstrações curtas",
    "workflows": {
      "copy-next": {
        "title": "Encontre, copie e reutilize",
        "steps": [
          "Pesquise a palavra de exemplo “brew” no histórico.",
          "Copie o item correspondente.",
          "Cole no app de destino. O trecho mostra busca e cópia; uma nova cópia tem ações rápidas separadas."
        ]
      },
      "drop-output": {
        "title": "Solte um arquivo e prepare a saída",
        "steps": [
          "Arraste uma imagem de exemplo do Finder até a prateleira superior.",
          "Abra a prateleira e selecione a imagem.",
          "Arraste ao destino ou salve uma captura como PNG. O trecho mostra a entrada na prateleira."
        ]
      },
      "meeting-note": {
        "title": "Da reunião à nota",
        "steps": [
          "Abra a reunião com seu link de entrada.",
          "Escolha Nova nota ou Vincular nota existente.",
          "Salve e reabra pelo evento ou prateleira. O trecho mostra criação e vínculo."
        ]
      }
    },
    "excerptLabel": "Reproduzir trecho",
    "guideLinkLabel": "Ler guia",
    "videoNotice": "Trechos da apresentação existente com dados de demonstração. As legendas do vídeo estão em inglês; as etapas usam seu idioma. O vídeo completo de 2:40 e os créditos musicais estão abaixo.",
    "preferencesTitle": "Preferências úteis",
    "preferences": [
      "Em Ajustes → Notificações e bem-estar, ative “Mostrar ilha quando inativa” para exibir uma ilha com o material escolhido para o estado recolhido no modo de recorte ou na posição da câmera quando não houver atividades. Desative a opção para ocultar a ilha inativa. Ilhas em posições personalizadas continuam visíveis. Se as telas usarem modos diferentes, o ajuste indica onde se aplica.",
      "Em Ajustes → Pet, veja uma prévia dos mascotes integrados e importados. “Mascote fixo” mantém o mesmo mascote. A rotação aleatória inclui todos por padrão. Escolha quem participa em “Mascotes para o sorteio”. O sorteio ocorre à meia-noite no horário local. Em “Intervalo de troca”, escolha “Personalizado” para definir uma duração de 1 segundo a 99:59:59. O valor inicial é de 1 hora. Veja a prévia do primeiro quadro antes de importar um mascote. Os mascotes ficam visíveis em uma grade de 6 colunas, com os importados primeiro e rolagem vertical dentro de uma área de 300 pontos de altura. Importe mascotes pelo topo dessa área e remova os importados nos próprios cartões. Os cartões selecionados usam a mesma superfície neutra Liquid Glass dos ajustes de aparência. A barra de rolagem interna fica visível, e as bordas superior e inferior usam os mesmos efeitos de esmaecimento e escala da página de ajustes. Na rotação aleatória, Intervalo de troca fica logo abaixo de Modo do mascote, seguido da escolha do lado. Na rotação aleatória, Selecionar Todos muda para Desmarcar Todos quando todos os pets estão selecionados. Esvaziar a seleção oculta o pet até você selecionar um novamente.",
      "Ative agitar ao arrastar para revelar a prateleira. Notas de contexto usam sua própria tecla mantida.",
      "Escolha a saída de áudio na área de mídia e fonte automática ou player preferido nos Ajustes. Isso não atribui um dispositivo diferente a cada app.",
      "Sons e estatísticas do teclado são independentes e usam Monitoramento de Entrada. O mixer exige macOS 14.4+ e Gravação de Áudio do Sistema.",
      "O resumo diário oferece 8 modelos, prévia e exportação PNG manual ou diária, com pasta própria.",
      "Em Ajustes → Informações do sistema, ative “Separado”, “Combinado” (duas linhas) ou ambos. “Ícone de status combinado” reúne bateria, Wi-Fi e uma métrica ao vivo; clique para abrir o monitoramento do sistema. Ilhas com posição personalizada também podem mostrar esses ícones.",
      "Em Ajustes → Rede, ative um proxy http, https, socks5 ou socks5h para comandos e verificações de atualização dos CLIs de IA, gerenciamento de dependências e ferramentas recomendadas, e downloads de mídia. O status da conexão verifica o host e a porta do proxy. Quando ativado, este proxy também é usado para consultas de cota do GPT e do Codex.",
      "Ao abrir os ajustes, uma barra de rolagem fina aparece se o conteúdo da barra lateral ultrapassar a área visível. Ela fica oculta quando todo o conteúdo cabe nessa área. Escolha Sair na parte inferior da barra lateral dos Ajustes. As estatísticas de digitação e as atividades do resumo diário pendentes são salvas antes de fechar. Se não for possível salvar, o app permanece aberto para você tentar novamente.",
      "O monitoramento de atividade de IA libera a memória temporária após cada execução de um detector, inclusive em caso de falha. Desativar a animação da tampa interrompe as consultas ao sensor; detecção de mídia e mixer compartilham o monitoramento de reprodução. As baterias de acessórios, o catálogo de apps e os calendários são atualizados a cada 180 segundos em horários alternados. Os lembretes seguem o intervalo escolhido, 45 minutos por padrão, e respondem ao despertar e ao bloqueio.",
      "A limpeza ignora itens cuja ausência foi confirmada e repete uma vez os movimentos interrompidos para o Lixo após verificações de segurança. Falhas de acesso continuam visíveis.",
      "A limpeza exclui itens protegidos contra exclusão, arquivos de comunicação como sockets e diretórios inacessíveis de outras contas. O Acesso Total ao Disco não remove essas restrições. Diretórios protegidos não são esvaziados recursivamente; falhas reais de acesso continuam visíveis.",
      "Se a limpeza encontrar um erro de acesso, o app verifica o estado atual do Acesso Total ao Disco antes de mostrar o assistente de autorização. Uma permissão já concedida não gera outra solicitação; os erros de arquivos continuam visíveis nos resultados.",
      "Ao sair, as estatísticas de digitação e as atividades do resumo diário são salvas sem esperar uma parada de hardware bloqueada do mixer. Desativar a mixagem enquanto zisla permanece aberto ainda restaura a reprodução antes de concluir a operação.",
      "Clique duas vezes no conteúdo de um item do histórico da área de transferência para copiá-lo; uma marca de seleção aparece brevemente na linha. Um trackpad Force Touch também pode dar uma resposta tátil suave. Adicionar ou remover um favorito exibe uma breve confirmação no topo, mesmo quando o último favorito desaparece. Notas rápidas usa a mesma seleção de vidro móvel da barra lateral dos Ajustes. Botões de ação planos mostram um fundo e encolhem ao serem pressionados; as porcentagens do mixer sem mudo têm texto com mais contraste. Os filtros da área de transferência ficam no centro da barra de título. No modo Liquid Glass, arrastá-los mostra a mesma refração de cores dos Ajustes. A página aparece ao expandir a ilha e as trocas de módulo mantêm os efeitos de deslizamento e transição gradual. Uma onda suave de cor indica a direção do fluxo de energia no painel da bateria. Com Reduzir Movimento, o fluxo fica parado enquanto as leituras se atualizam e os botões mantêm o fundo de pressão sem mudar de tamanho. Se a busca pelo nome do lugar falhar após obter a localização, o clima mantém as coordenadas; cancelar continua interrompendo a solicitação."
    ]
  },
  download: {
    eyebrow: 'PRONTO QUANDO VOCÊ ESTIVER',
    title: 'Baixar zisla',
    copy:
      'Para Macs com Apple Silicon. Versões, outras arquiteturas e checksums estão na página de releases. Após instalar, o Sparkle verifica a assinatura primeiro e depois baixa, instala e reinicia manual ou automaticamente conforme seus ajustes, e as atualizações mantêm as permissões já concedidas. Ajustes → Feedback e atualizações reúne comentários, links do GitHub e Gitee, política de atualização, informações de versão e ações de atualização. A linha do tempo das notas nesta página mostra 3 versões por página, com o texto no idioma selecionado entre os 17 idiomas. Ao concluir uma atualização, aparece apenas um aviso breve; abra esta página para ler as notas, cuja janela não abre mais automaticamente ao iniciar. Clique em × para cancelar o download. Quando a atualização estiver pronta, escolha “Reiniciar para concluir a atualização”. Escolha “Verificar Atualizações” no controle compacto desta página e, se houver uma nova versão, “Baixar atualização”; a verificação, o progresso do download e a reinicialização ficam nesta página, sem janelas de atualização separadas.',
    primaryCta: 'Baixar',
    primaryCtaAriaLabel: 'Baixar o zisla',
    releaseCta: 'Ver release',
    releaseCtaAriaLabel: 'Ver os detalhes da release no GitHub',
    brewMono: 'HOMEBREW / UM COMANDO',
    brewNote: 'O Sparkle mantém o zisla atualizado, então o brew upgrade só substitui o app quando a cópia instalada é realmente mais antiga que a do tap — a partir do Homebrew 5.1.6 é lida a versão do próprio app. Nomear o cask, como em brew upgrade --cask zisla, usa os registros de instalação do Homebrew e pode levar você de volta à versão do tap depois de uma atualização do Sparkle. O tap serve apenas versões estáveis. Ele é um tap de terceiros e o app não é notarizado, por isso a primeira abertura exige "Abrir mesmo assim" em Ajustes do Sistema → Privacidade e Segurança.',
    copyBrewCommandAriaLabel: 'Copiar o comando de instalação do Homebrew',
    notes: {
      system: { term: 'Sistema', value: 'macOS 14 ou posterior · Configuração compatível atual: Mac com Apple Silicon' },
      install: { term: 'Instalação', value: 'Monte o DMG e arraste para Aplicativos' },
      package: { term: 'Pacote', value: 'Apple Silicon (arm64) · DMG' },
      architectures: { term: 'Outras arquiteturas', value: 'Página de releases' },
      mirror: { term: 'Espelho', value: 'Gitee Releases' },
    },
  },
  changelog: {
    releaseNotes: {
      'v0.1.28': [
        "Abra um teleprompter sempre visível pela barra de captura. Mova ou redimensione a janela, ajuste a velocidade, o tamanho do texto, o espaçamento e a opacidade, ou espelhe o texto. A gravação do teleprompter fica desativada por padrão.",
        "A ocultação inteligente identifica neste Mac os tipos de texto sensível selecionados e os cobre com desfoque ou mosaico de intensidade ajustável. Confira as marcações antes de compartilhar a captura.",
        "A Dynamic Island mostra o próximo item da fila de colagem e quantos restam. O histórico da área de transferência usa barras sobrepostas, volta ao topo ao mudar de página e anima a exclusão de uma entrada.",
        "Monitore as cotas do Delta pelo orçamento compartilhado com o Zed. Salve o Cookie da conta de dashboard.zed.dev em Zed / Delta; substituí-lo troca a conta monitorada nos dois aplicativos.",
        "Os seletores usam controles Liquid Glass compactos e arrastáveis. Copiar mostra uma marca e resposta tátil em trackpads compatíveis; os favoritos mostram confirmação. A seleção de notas move seu efeito de vidro, e botões e fluxo de energia respeitam Reduzir Movimento.",
        "As ferramentas de imagem e áudio animam a operação selecionada. Amplie comparações de imagens para ver detalhes e percorra as operações de áudio sem cortar o último item.",
        "Os itens temporários da área de transferência têm um nome mais claro e cópias Unicode com bytes diferentes são preservadas. Os títulos de notas rápidas selecionadas ficam brancos. O Shelf corrige falhas e pastas duplicadas após recarregar marcadores.",
        "A exportação de gravações termina no fim da mídia e respeita o cancelamento. Downloads preservam os arquivos durante a multiplexação. O tratamento de tempos de mídia, da alternativa de localização do clima e de diagnósticos traduzidos está mais confiável.",
        "O monitoramento ocioso, o cache de ícones e as atualizações de contagem regressiva reduzem o trabalho em segundo plano. Os resumos diários preservam o tempo de tela aninhado; as estatísticas de digitação e os arquivos parciais de sessões de IA mantêm as novas tentativas.",
        "O site pausa partículas fora da tela e respeita Reduzir Movimento. A navegação da ajuda acompanha o guia visível e a introdução pausada é redesenhada após redimensionar.",
      ],
      'v0.1.27': [
        'Pressione ⇧⌘S para buscar módulos, ajustes e ferramentas. A paleta de comandos também executa atalhos da Apple e envia perguntas a uma CLI de IA configurada.',
        'Compartilhe arquivos da bandeja na mesma rede por código QR ou link válido por 1 a 60 minutos. Arraste arquivos para uma predefinição para mover, compactar ou converter.',
        'Cole texto, imagens e arquivos na ordem em que foram copiados, inclusive os repetidos. As ações rápidas buscam as palavras copiadas nas notas rápidas e no histórico da área de transferência.',
        'Escolha o material da ilha recolhida por tela. No recorte ou na câmera, oculte a ilha quando ociosa ou veja downloads e cotas nas laterais. O estilo esqueumórfico inclui um temporizador mecânico.',
        'Volte a editar uma captura guardada ou ajuste a seleção a uma imagem fixada. Use setas de espessura variável ou Control+C com o retângulo ou o marca-texto para selecionar várias linhas. O conta-gotas mostra o atalho de cópia.',
        'Repita marcas d’água de texto ou imagem em fotos e PDFs. Os links internos do PDF preservam seus destinos. Inclua a ilha ao gravar a tela ou uma região.',
        'Ajuste volume e brilho ou silencie o microfone padrão no mixer. Mantenha o Mac ativo por um período definido. O reprodutor mostra todos os artistas e a letra sincronizada.',
        'Instale plugins locais de pastas ou arquivos ZIP. Publique cartões de status com ações na tela inicial via zislactl. Sincronize Skills com todos os agentes gerenciados.',
        'Escolha se as cotas ficam sempre visíveis. O monitor de IA recupera o uso do Rakazo e do Grok Build e exibe mais tarefas.',
        'Na primeira abertura, conheça os recursos sob um céu que muda da manhã à noite. Os lembretes variam conforme a hora. Consulte o histórico multilíngue e receba um breve aviso após atualizar.',
        'A ilha abre e fecha com mais fluidez. Há menos consultas em segundo plano e menor consumo de memória. Desenvolvedores podem registrar métricas de CPU, memória, disco, rede e threads em JSONL.',
      ],
      'v0.1.26': [
        'Fixe na mesa itens da prateleira, do histórico da área de transferência, das notas rápidas ou do calendário. Mova os cartões, ajuste seu tamanho, edite textos compatíveis ou deixe um cartão acima das janelas dos apps.',
        'Encontre imagens da área de transferência pelo texto reconhecido no Mac. Crie um ZIP com os itens selecionados da prateleira, redimensione ou converta imagens ou envie mídias ao estúdio de gravação.',
        'Escolha o modo e a posição da ilha em cada monitor ou oculte-a em uma tela. Command+Seta para a esquerda e Command+Seta para a direita percorrem os módulos visíveis. A transição gradual aparece quando Reduzir Movimento está desativado. Nas notas rápidas, Command+Seta para cima leva da primeira nota à última, e Command+Seta para baixo leva da última de volta à primeira.',
        'Use várias contagens regressivas com nome junto com o Pomodoro. Pause, retome ou cancele cada uma separadamente. Na ilha recolhida, o sol indica tela sempre ativa, e o notebook indica bloqueio do repouso por inatividade.',
        'Veja uma prévia dos bichinhos e mantenha um fixo ou escolha um grupo para alternar aleatoriamente à meia-noite no horário local ou em um intervalo personalizado.',
        'Acompanhe separadamente as cotas Gemini e Claude/GPT do Antigravity. As cotas de chat do Gemini App são independentes do Gemini CLI. O histórico de tokens recupera o uso do Antigravity, dos logs locais do Gemini CLI e das sessões arquivadas do Codex.',
        'As ações rápidas passam a oferecer Busca Yuanbao. Em uma configuração nova, Busca Yuanbao é o padrão quando a região do macOS é a China continental. Nas demais regiões, o padrão é Google. As atualizações mantêm o buscador escolhido.',
        'A previsão preenche dados ausentes com outras fontes e mostra a hora ao lado do botão de atualizar. O Mail continua disponível durante atualizações em segundo plano, e a ilha responde ao pausar o QQ Music.',
        'Os cartões de download ignoram eventos antigos e arquivos temporários do sistema. A ilha abre no espaço ativo em tela cheia. A limpeza de disco encontra mais backups de tarefas de agentes e duplicatas ocultas. As estatísticas de digitação fazem menos cálculos a cada tecla.',
        'O site oferece ajuda passo a passo nos 17 idiomas e um vídeo de apresentação atualizado de dois minutos.',
      ],
      'v0.1.25': [
        'Inicie a limpeza de arquivos desnecessários nos utilitários com suas configurações atuais. O progresso e os resultados aparecem na ilha; as mensagens de resultado da IA continuam legíveis antes de voltar à limpeza.',
        'O conteúdo das capturas fixadas acompanha o tamanho da moldura ao usar a barra de ferramentas, o trackpad ou os cantos, inclusive em imagens HDR.',
        'A lista de previsão do tempo mostra um único horário de atualização e reúne as fontes sem entradas repetidas.',
        'As estatísticas de digitação recuperam a barra de rolagem vertical e o painel permanece dentro da área visível.',
        'As ferramentas de áudio se ajustam à área visível das configurações, com rolagem separada para a lista de operações e o painel de edição.',
        'O mixer de volume dos aplicativos oculta fontes de áudio inativas, mantém os controles de volume e silêncio salvos e permite tentar novamente quando a detecção de áudio falha.',
      ],
      'v0.1.24': [
        'O histórico da área de transferência permite pesquisar e agrupar pelo aplicativo de origem. As ações rápidas reconhecem comandos que contêm here-documents.',
        'A limpeza do sistema pode ser executada em segundo plano, com progresso e resultados na ilha. A limpeza do disco identifica instalações duplicadas e arquivos deixados por atualizações de aplicativos.',
        'Todas as pastas de saída podem ser restauradas ao padrão em uma ação. Os grupos e a ordem das páginas de ajustes foram reorganizados.',
        'Dispositivos compatíveis podem gravar em HDR. O reconhecimento de texto, a tradução e as prévias HDR de capturas foram restaurados; a seleção de janelas inclui os ajustes do zisla.',
        'As notas rápidas permitem navegar com Command e as setas. O texto colado mantém a tipografia nativa do corpo do texto.',
        'Os ajustes de cota de IA permitem regiões independentes. O histórico diário e as cores da cota restante são consistentes entre cartões expandidos e avisos compactos. Cancelar um turno do Kimi limpa os erros; uma atualização de assinatura cancelada não lê credenciais.',
        'As prévias filtram janelas fechadas e duplicadas, respeitam sua identidade durante métodos alternativos e ficam ocultas enquanto os menus de contexto do Dock estão abertos.',
        'O monitoramento de mídia atualiza fontes desatualizadas e encerra a atividade de áudio quando as amostras param. O volume por aplicativo é mantido, e os fades seguem o tempo das amostras decodificadas. Sons e estatísticas do teclado tratam a ausência de reprodução e dados vazios.',
        'As permissões são atualizadas após a concessão do acesso, com uma ajuda para arrastar o aplicativo na configuração. Falhas de ferramentas recomendadas continuam legíveis.',
      ],
      'v0.1.23': [
        'As ferramentas de imagem ganham nove operações locais: compressão, conversão entre cinco formatos, tamanho e recorte, comparação do menor formato, rotação e espelhamento, marcas d’água, mosaico e desfoque, reconhecimento de texto e tabelas e remoção de fundo. Há exportação em lote e ZIP, com pastas separadas para ferramentas PDF e de imagem.',
        'As ferramentas de áudio ganham 27 operações locais de conversão, edição, divisão, união, mixagem, extração, normalização LUFS, efeitos, canais e etiquetas. Exigem FFmpeg e ffprobe; escolha um arquivo ou pasta de exportação.',
        'O monitoramento de contas de IA mostra anéis de cota restante, horários de renovação e avisos de cota baixa nos layouts da ilha, incluindo janelas 5h/7d e orçamentos Cursor em USD quando disponíveis. Os resumos diários podem incluir as cotas reais e os horários da consulta.',
        'Escolha uma data nos gráficos de uso de IA ou no mapa de calor para ver tokens de entrada, saída e totais por provedor e modelo. Consulte, exporte todo o histórico como .xlsx ou limpe-o nos Ajustes. A tela inicial agrupa tarefas de IA por app e mostra os resultados da exportação de resumos na ilha.',
        'Eventos com link de reunião mostram contagem regressiva a partir de 10 minutos antes e permitem entrar com um clique. Crie notas de reunião ou vincule e desvincule notas contextuais. O Mail permite marcar toda a caixa de entrada como lida.',
        'A bandeja ganha busca, filtros e seleção múltipla para copiar, compartilhar ou enviar às notas rápidas. Converta imagens em PDF, reconheça texto para notas e abra os vídeos selecionados no estúdio de gravação.',
        'Escolha modos automáticos de energia para tomada e bateria, com a opção de manter baixo consumo em 20% ou menos. Carregue até 100% imediatamente quando o macOS oferecer a ação. Os Ajustes dão acesso ao histórico do sistema, à exportação .xlsx e à limpeza.',
        'Os layouts Pomodoro compactos horizontais e verticais ganham progresso, pausa, retomada e reinício. Passar o ponteiro sobre os controles mantém a ilha recolhida, inclusive no layout vertical com mais informações.',
        'Capturas longas ganham rolagem automática lenta da janela escolhida. Captura HDR está disponível em aparelhos compatíveis; a edição mantém os ajustes de renderização e exportação da imagem.',
        'As ações rápidas podem reparar um app que não abre após verificar integridade, assinatura e política de segurança do macOS. Reordene ações por tipo, veja mais exemplos e use símbolos regionais ou códigos de moeda com prefixo. Consultas de voos, trens e encomendas têm prioridade.',
        'Os Ajustes separam layout da Dynamic Island, resumo diário, notificações e cuidados e fluxo de trabalho em páginas próprias. Reordene prioridades compactas e, se desejar, atualize componentes instalados diariamente. A limpeza de gravações fica em Monitor e Limpeza do Sistema e mantém as transcrições.',
        'Downloads do navegador usam nomes reais de destino quando disponíveis. Renderização ociosa, varreduras de IA, carregamento de histórico e reprodução no estúdio consomem menos recursos. Logos compactos de IA, cartões de cota e animações foram ajustados; rolagem do clima, arrastos para a bandeja, escritas de Mail e preservação do histórico da área de transferência foram corrigidos.',
        'A página inicial ganha um tour de 160 segundos iniciado por clique e um link para o vídeo original. O site continua utilizável sem WebGL e os apps recomendados incluem o espaço de trabalho de terminal Zshell.',
      ],
      'v0.1.22': [
        'O estúdio adiciona suavização da pele, brilho, afinamento de rosto e corpo, predefinições de voz ajustáveis e monitoração opcional do microfone. Os efeitos podem ser ajustados antes de gravar e durante a edição.',
        'Rastros suaves do cursor permitem escolher a cor. A reprodução no estúdio mostra o resultado editado com faixas, efeitos e áudio.',
        'Ajustes → Local de salvamento separa downloads, capturas, gravações, Ações rápidas e relatórios diários. Os locais antigos são mantidos na atualização e cada pasta pode ser alterada de forma independente.',
        'A limpeza opcional move itens ao Lixo a cada 7, 15 ou 30 dias. Escolha itens confiáveis ou todos os processáveis, incluindo os que exigem revisão; vem desativada. A limpeza de disco também permite revisar pastas de IA sem sessões mantidas, protegendo sessões conservadas e pastas novas.',
        'O histórico do clipboard pode excluir entradas com mais de 7, 15 ou 30 dias automaticamente e manter favoritos. A exclusão automática vem desativada.',
        'Notas rápidas mostra anexos manuscritos e permite editar o texto antes ou depois pelo app Notas, preservando os anexos originais.',
        'O monitor de IA oculta cotas restantes, mantém o uso diário e melhora a rolagem de gráficos e os rótulos de meses. Os ajustes de bateria ficam em Estado do sistema.',
        'Quiet.md entra nas recomendações para notas locais, com instalação e gerenciamento em Ajustes.',
        'Bilibili baixa a parte selecionada do vídeo e aceita mais formatos de links. A exclusão no calendário afeta a ocorrência recorrente selecionada. Capturas fixadas permanecem entre novas capturas, com rótulos mais claros e indicadores de tamanho mais confiáveis.',
      ],
      'v0.1.21': [
        'O monitoramento do sistema mantém por padrão todo o histórico por minuto, existente e novo, até você apagá-lo. Os gráficos por período e a exportação .xlsx continuam disponíveis.',
        'Downloads, gravações e capturas de tela compartilham um local. O diálogo para salvar capturas abre na pasta de download atual; o ajuste duplicado de local das gravações foi removido.',
        'O local de exibição dos indicadores de status e sua entrada de busca aparecem apenas nas pílulas com posição personalizada. A linha fica oculta em layouts com recorte ou pílulas na câmera quando só podem usar a barra de menus.',
        'A contagem regressiva das Ações Rápidas usa uma barra de progresso inferior nos layouts com recorte. As pílulas mantêm o progresso por todo o contorno.',
      ],
      'v0.1.20': [
        'Escolha entre oito modelos, selecione dados de uso, digitação, sistema e atividade zisla e confira a prévia. Exporte um PNG manualmente ou em um horário diário. O histórico de Tempo de Uso entra quando ativado e disponível; dados ausentes não são apresentados como zero medido.',
        'Ajuste o intervalo para pausas, água, movimento e descanso dos olhos. As mensagens acompanham o horário do dia. Pausas naturais, bloqueio e repouso reiniciam a contagem. Concluir o foco ou trabalhar com notas pode mostrar um retorno breve. Ative ou desative nos Ajustes. Salve uma nota editável para uma página, janela ou mesa e veja-a ao voltar. Anexe uma captura de janela, gerencie as notas na prateleira e configure lembretes recorrentes de uma hora a três dias, ou desative-os.',
        'Use a posição da câmera ou escolha uma posição na borda da tela. A posição personalizada é lembrada ao trocar de modo. Layouts compactos horizontais e verticais ajustam o comprimento a ícones, tarefas de IA, downloads e mídia, com uma opção para exibir mais informações. Escolha uma onda ou brilho da capa; o progresso também aparece nos layouts compactos e flutuantes.',
        'Escolha no catálogo ampliado de animais e personagens ou importe uma imagem, animação ou vídeo compatível com um nome próprio. Posicione o mascote em um lado da ilha e remova os importados nos Ajustes. Animações de até 30 segundos e arquivos de até 100 MB.',
        'Grave tela, janela ou região com áudio do sistema, microfone e câmera opcionais. Edite vídeos, áudio, imagens e texto em várias faixas, adicione animações, zooms e legendas e confira uma prévia nítida. Escolha proporção original, 16:9, 9:16, 1:1 ou 4:3. Exporte vídeo, GIF, Live Photo ou áudio; alguns formatos exigem FFmpeg. Propostas opcionais de IA são revisadas antes de aplicar.',
        'Capture, fixe ou una capturas com rolagem usando atalhos personalizáveis. Destaque áreas, extraia partes da imagem, arredonde cantos e preserve anotações ao exportar. Reconheça e copie texto, traduza e copie o resultado ou exporte tabelas reconhecidas como .xlsx. Guarde capturas na prateleira. Os ajustes verificam conflitos com voz e Ações Rápidas.',
        'Há detecção de tarefas do Cursor, além de uso numérico e cotas de assinatura disponíveis do Cursor e Muse Code; execuções longas de ferramentas no Cursor continuam visíveis. IPs têm ações separadas para consulta e abertura do link. A conversão reconhece subunidades monetárias e o catálogo inclui Emoji 18.0.',
        'Ajuste o volume e silencie separadamente os apps que reproduzem áudio. Requer macOS 14.4 ou posterior e permissão de gravação de áudio do sistema. Disponível nos Ajustes, fora do carrossel de módulos da ilha. Veja os estados em Ajustes → Permissões, inicie pedidos compatíveis ou abra a página correspondente do sistema. As boas-vindas iniciais usam a mesma lista e identificam permissões com configuração manual. Totais de voz, duração do ditado, velocidade e tempo economizado também aparecem no painel do teclado. Novas configurações ativam sons e estatísticas, com controles separados. Selecione arquivos durante a composição para anexá-los à mensagem. Leia as notas de versão antes da instalação e depois de reiniciar.',
      ],
    },
    eyebrow: 'Registro de alterações',
    title: 'O que mudou em cada versão do zisla: novos recursos, melhorias e correções.',
    lede: 'O que mudou em cada versão do zisla: novos recursos, melhorias e correções.',
    ariaLabel: 'histórico de versões do zisla',
    releaseCountLabel: 'versões',
    latestLabel: 'mais recente',
    shippedLabel: 'publicado',
    latestBadge: 'Mais recente',
    noteLabel: 'versão',
    pagerAriaLabel: 'Páginas do changelog',
    pageLabel: 'Página {page}',
    prevPageLabel: 'Anterior',
    nextPageLabel: 'Próxima',
  },
  faq: {
    eyebrow: 'RESPOSTAS DIRETAS',
    title: 'Perguntas frequentes.',
    lede: 'Permissões, privacidade e compatibilidade.',
    items: {
      audience: {
        question: 'Para quem é o zisla?',
        answer: 'Para usuários de Mac que querem IA, mídia, arquivos e agenda em um só lugar. Telas sem notch também são compatíveis.',
      },
      aiPrivacy: {
        question: 'O zisla lê minhas conversas de IA?',
        answer: 'Não. O monitor de IA lê apenas o estado das tarefas, nunca o texto de prompts ou respostas.',
      },
      copyAssistant: {
        question: 'As ações rápidas abrem ou enviam o que copio?',
        answer: 'Não. O reconhecimento e a prévia acontecem no Mac, e o próximo passo só é executado após sua confirmação.',
      },
      permissions: {
        question: 'Quais permissões do sistema o zisla precisa?',
        answer: '<p>Ajustes → Permissões reúne estados, solicitações e links para os Ajustes do Sistema. Algumas permissões exigem configuração manual. Você escolhe quais pedidos iniciar; as boas-vindas iniciais também oferecem esses controles.</p><p>Gravação de tela e áudio do sistema, microfone e câmera atendem captura, gravação, mixer e espelho conforme a função. O ditado também usa reconhecimento de fala. Calendários, Lembretes, Localização, Bluetooth e Automação atendem os recursos relacionados. Adicionar uma cidade de clima manualmente não exige localização.</p><p>Novas configurações ativam sons do teclado e estatísticas, desativáveis separadamente. Eventos globais exigem monitoramento de entrada. As estatísticas guardam contagens, códigos de teclas, horários e nomes de apps, nunca o texto digitado. Acessibilidade permite inserção, gestos, limpeza e controle de janelas.</p><p>Acesso Total ao Disco pode ser necessário para o índice local de e-mail e o histórico de Tempo de Uso dos relatórios diários. O seletor de arquivos concede acesso à pasta escolhida. Desative recursos no zisla ou revogue permissões em Ajustes do Sistema → Privacidade e Segurança.</p>',
      },
      localVoice: {
        question: 'Como uso um modelo local para revisar a transcrição de voz?',
        answer: `
      <p>Ollama, LM Studio e outros serviços locais compatíveis com OpenAI são aceitos.</p>
      <ol>
        <li>Baixe ou carregue o modelo desejado no aplicativo de modelos locais e inicie o serviço.</li>
        <li>Abra Ajustes → Voz → Modelos Locais, adicione e ative uma configuração, escolha Ollama ou LM Studio e informe a URL do serviço. Para outros serviços compatíveis com OpenAI, escolha também LM Studio. Deixe API Key vazio se o serviço não exigir autenticação.</li>
        <li>Selecione um modelo descoberto automaticamente e escolha essa configuração em Modelo de Organização de Voz → Usar Modelo.</li>
      </ol>
      <p>O zisla sugere um modelo Gemma 4 QAT com base no chip e na memória RAM total. O modelo recomendado não é baixado nem carregado automaticamente.</p>
    `.trim(),
      },
      network: {
        question: 'O zisla acessa a Internet?',
        answer: 'Clima, verificações de atualização assinadas, downloads iniciados por você e limpeza de voz remota opcional usam a rede sob demanda. Quando faltam letras sincronizadas, o título e o artista atuais são enviados ao LRCLIB; sem uma faixa correspondente, o app também consulta NetEase Cloud Music, Kuwo Music, Kugou Music e QQ Music para obter letras e créditos completos dos artistas. A detecção de links é local. O modelo local revisa o texto após a transcrição; o reconhecimento de voz da Apple ainda pode usar a rede, dependendo do idioma e do suporte do sistema. O monitoramento de cotas de IA ativado também consulta os serviços dos provedores selecionados.',
      },
      multiDisplay: {
        question: 'O zisla funciona com vários monitores?',
        answer: 'Sim: vários monitores, Spaces e apps em tela cheia; expandir nunca rouba o foco. Com o navegador em tela cheia, passe o cursor sobre a ilha para expandi-la no mesmo espaço. Com várias telas conectadas, Ajustes → Geral → Modos de tela permite escolher para cada tela o modo Dynamic Island (posição da câmera ou personalizada), o modo notch ou ocultar. Com uma tela, esse ajuste fica oculto e vale a aparência global; ao reconectar, as configurações salvas de cada tela são restauradas. Expandir a ilha, usar ações rápidas, gravar e exibir mensagens temporárias substitui apenas a ilha da própria tela. Escolha em quais telas as notificações de atividade aparecem. Escolha separadamente preto, vidro fosco ou Liquid Glass para a ilha recolhida de cada tela em que ela aparece. Telas sem uma seleção própria usam o material global.',
      },
      intel: {
        question: 'Posso usar em um Mac Intel?',
        answer: 'Pode existir uma build para Intel, mas a compatibilidade não é garantida. A configuração compatível atual é Apple Silicon.',
      },
      storage: {
        question: 'Onde o zisla armazena os dados?',
        answer: 'Os dados locais ficam em ~/Library/Application Support/zisla/. As estatísticas de digitação ficam separadas em ~/Library/Application Support/zisla/typing-stats.sqlite3. As notas rápidas usam o app Notas do sistema. Ajustes → Local de salvamento oferece pastas independentes para downloads, ferramentas PDF e de imagem, capturas, gravações, ações rápidas e resumos diários. A atualização preserva os locais já escolhidos; depois, cada pasta pode ser alterada separadamente. Restaure todas as pastas de salvamento padrão em uma única ação.',
      },
    },
  },
  developers: {
    eyebrow: 'CÓDIGO ABERTO POR PADRÃO',
    title: 'Recursos para desenvolvedores.',
    lede: 'Licença PolyForm Noncommercial 1.0.0: apenas uso não comercial, como está ou compilado a partir do código-fonte.',
    docs: {
      macos: { title: 'Guia de desenvolvimento macOS', description: 'Recursos, build, testes e registro CPU/CPI, memória, rede, disco e threads em JSONL para depuração/versão oficial' },
      architecture: { title: 'Arquitetura e desempenho', description: 'Acionamento no topo, janelas e design de desempenho' },
      cli: { title: 'Integração CLI', description: 'Comandos e campos do zislactl' },
      releasing: { title: 'Assinatura e release', description: 'Assinatura, notarização e processo de release' },
      contributing: { title: 'Guia de contribuição', description: 'Ambiente, branches, commits e requisitos de pull request' },
    },
    quickStartMono: 'INÍCIO RÁPIDO / CÓDIGO-FONTE',
    quickStartHeading: 'Execute a partir do código ou conecte suas próprias tarefas.',
    copyRunCommandAriaLabel: 'Copiar o comando para executar a partir do código-fonte',
    githubRepoLabel: 'Repositório GitHub',
    giteeRepoLabel: 'Repositório Gitee',
    checksumLabel: 'SHA-256',
    performancePoints: [
      'Compatível com vários monitores, Spaces e apps normais em tela cheia; expandir nunca ativa o app nem rouba o foco',
      "Usa um fundo opaco quando Reduzir Transparência está ativado",
      'Liquid Glass no macOS 26+, com fallback automático para materiais nativos no macOS 14 e 15',
    ],
  },
  film: {
    title: "Vídeo de apresentação",
    videoAriaLabel: "Vídeo de apresentação do zisla",
    openVideoLabel: "Abrir vídeo",
    playbackError: "Não foi possível reproduzir o vídeo.",
    musicLabel: "Música",
    excerptLabel: "Trecho",
  },
  footer: {
    brandHomeAriaLabel: 'Voltar ao início do zisla',
    previewChannelLabel: 'Canal Preview',
    tagline: 'Código aberto, nativo e sob seu controle.',
  },
  pageLoadError: { message: "Não foi possível carregar esta página. Recarregue-a para tentar novamente.", reloadLabel: "Recarregar" },
  common: {
    copyCommandTitle: 'Copiar comando',
    copiedAriaLabel: 'Copiado',
  },
  toast: {
    runCommandCopied: 'Comando de execução copiado',
    zislactlCopied: 'Comando zislactl copiado',
    brewCommandCopied: 'Comando de instalação do Homebrew copiado',
  },
});
