# Projeto de arquitetura e desempenho

**Português (Brasil)** | [Idiomas da documentação](../../../README.md)

## Ativação na borda superior

O estado oculto não tem uma janela transparente. `PointerEdgeMonitor` instala observadores globais e locais `NSEvent` para movimento e arrasto do mouse; `ScreenLayoutEngine` usa somente geometria para determinar se o ponteiro entra na área de 6 px no centro superior de cada tela.

Cada tela tem uma identidade estável combinando `NSScreenNumber` com seu `CGDirectDisplayID`. O layout é ancorado em `screen.frame.maxY`, permitindo coordenadas negativas, telas empilhadas verticalmente e telas externas sem recorte.

Com várias telas conectadas, Ajustes → Geral → Modos de tela permite escolher para cada tela o modo Dynamic Island (posição da câmera ou personalizada), o modo notch ou ocultar. Com uma tela, esse ajuste fica oculto e vale a aparência global; ao reconectar, as configurações salvas de cada tela são restauradas. Expandir a ilha, usar ações rápidas, gravar e exibir mensagens temporárias substitui apenas a ilha da própria tela. Escolha em quais telas as notificações de atividade aparecem. Escolha separadamente preto, vidro fosco ou Liquid Glass para a ilha recolhida de cada tela em que ela aparece. Telas sem uma seleção própria usam o material global.

Em Ajustes → Notificações e bem-estar, ative “Mostrar ilha quando inativa” para exibir uma ilha com o material escolhido para o estado recolhido no modo de recorte ou na posição da câmera quando não houver atividades. Desative a opção para ocultar a ilha inativa. Ilhas em posições personalizadas continuam visíveis. Se as telas usarem modos diferentes, o ajuste indica onde se aplica.

“Ilhas flutuantes no modo recolhido” vem desativado. No recorte ou na posição da câmera, avisos temporários, cotas e progresso de downloads aparecem em cápsulas laterais. Cada lado comporta no máximo uma cápsula. O silenciamento do microfone é um aviso temporário que segue a prioridade dos lembretes temporários e se recolhe automaticamente após a duração de retorno visual existente. Não há ícone permanente para um dispositivo silenciado. Todas as cápsulas têm a mesma altura que a cápsula de mudo. Tarefas de IA prolongadas e mídia permanecem na ilha principal. Nos dois estilos de cota, o ícone do provedor fica no centro do anel. O estilo compacto mostra apenas o anel e o ícone; o detalhado acrescenta os valores. A largura da cápsula detalhada se ajusta ao conteúdo. O mascote se desloca para fora no próprio lado. Na animação ao estilo do iPhone, a cápsula se afasta da ilha principal, esticando uma ponte mais grossa junto à ilha principal e mais fina em direção à cápsula, espelhada à esquerda e à direita, que se estreita até se romper. Em repouso, a cápsula fica totalmente separada. Ao desaparecer, ela inverte o movimento e volta a se unir à ilha principal. As cápsulas continuam visíveis nas capturas de tela. Todas as ilhas flutuantes e pontes temporárias herdam o material recolhido escolhido — preto, vidro fosco ou Liquid Glass —, incluindo a seleção de cada tela.

Em versões de depuração, `ZISLA_DEBUG_COLLAPSED_BUBBLES=1 make run` injeta atividade simulada de IA, cotas e downloads. Use `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed make update` para ver valores detalhados das cotas. `make run` e `make update` repassam essa variável de ambiente apenas às versões de depuração. Use `ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP=1 make update` para repetir a mesma sequência de entrada e saída, com uma pausa entre as fases. Combine com `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed` para mostrar os valores das cotas. Essa animação não altera o ajuste Reduzir Movimento do macOS.

Execute `ZISLA_DEBUG_DOWNLOAD_PROGRESS=1 make update` para simular um download no modo de entalhe ou na posição da câmera. A linha de progresso parte da esquerda e percorre o contorno no sentido horário em 4 segundos. O contorno fica completo por 1 segundo e o ciclo se repete. Execute `make update` para encerrar a prévia.

## Janela

Uma nova conexão de fones substitui qualquer aviso de conexão ainda visível. O mesmo aviso não ocupa as duas cápsulas laterais.

A ilha principal mantém um `.borderless + .nonactivatingPanel`:

- Usa o nível `.statusBar` e não cobre a tela bloqueada nem o menu do sistema.
- `.canJoinAllSpaces + .fullScreenAuxiliary` oferece suporte a Spaces e aplicações comuns em tela cheia.
- A expansão ao passar o ponteiro nunca chama `NSApp.activate`, portanto não tira o foco da aplicação atual.
- O estado oculto usa `orderOut`, para que a área da barra de menus não seja ocupada por uma janela transparente.

Os painéis esquerdo e direito de notificação são criados sob demanda e ocultados assim que suas filas ficam vazias.

Os cartões usam painéis sem ativação. Por padrão, ficam acima dos ícones da mesa e abaixo das janelas normais. Zisla guarda os itens em desktop-pins na sua pasta de dados. Prateleira, notas e calendário mantêm referências aos itens originais. A área de transferência mantém uma cópia local.

A paleta usa um painel independente que não ativa o aplicativo. Ao abri-lo de forma explícita, você dá o foco do teclado a ele. Com a integração ativa, a seleção passa o UUID selecionado como argumento separado a `/usr/bin/shortcuts`. O Zisla inclui a paleta nas imagens das telas e fecha o painel antes de mostrar a interface de seleção da captura.

## Transferência pela rede local

A bandeja abre a escuta HTTP quando o usuário inicia o compartilhamento. A escuta usa um endereço IPv4 de Wi-Fi ou Ethernet e verifica a sub-rede do destinatário. A URL aleatória autoriza vários downloads da seleção até expirar. Cada download fecha a própria conexão. A escuta e o descritor são liberados quando o link expira, o compartilhamento é cancelado, a escuta ou a leitura falha ou o app é fechado. Os ZIPs temporários são removidos do diretório após a abertura.

## Estado e concorrência

Na mesma linha do Qoder, marque “Internacional” e “China” separadamente. O título, o campo de entrada e as ações de cada credencial de site ficam na mesma linha. Durante a rolagem, as linhas expandidas diminuem um pouco na borda superior e aumentam na inferior. “Reduzir Movimento” desativa esse efeito.

- AppKit, o estado SwiftUI e o controle de janelas permanecem em `MainActor`.
- A limpeza exclui itens protegidos contra exclusão, arquivos de comunicação como sockets e diretórios inacessíveis de outras contas. O Acesso Total ao Disco não remove essas restrições. Diretórios protegidos não são esvaziados recursivamente; falhas reais de acesso continuam visíveis.
- Ao sair, as estatísticas de digitação e as atividades do resumo diário são salvas sem esperar uma parada de hardware bloqueada do mixer. Desativar a mixagem enquanto zisla permanece aberto ainda restaura a reprodução antes de concluir a operação.
- O monitoramento em segundo plano abre o sensor da tampa e cria a camada de animação apenas quando a animação está ativada; desativá-la ou suspender a sessão interrompe as consultas. A detecção de mídia e a mixagem de aplicativos compartilham um monitor de reprodução. Processos de áudio inativos ignoram consultas PID do microfone.
- A limpeza registra itens cuja ausência foi confirmada sem aumentar a contagem de itens movidos ou os bytes liberados. Um movimento interrompido para o Lixo é repetido uma vez após verificar a identidade original do arquivo e sua elegibilidade. Falhas de permissão continuam sendo falhas.
- O LaunchAgent de debug inicia com `make run` ou `make update`, reinicia após saídas anormais e permanece parado após uma saída bem-sucedida. `make stop` continua removendo os recursos gerenciados.
- `CodexSessionActivityDetector` consulta cada processo ancestral compartilhado uma vez por varredura. Os resultados não passam para a próxima varredura, que verifica novamente as mudanças de processos.
- Após uma falha de acesso a arquivo, a limpeza verifica o Acesso Total ao Disco atual. Apenas acesso negado ou ainda não solicitado abre o assistente; permissões concedidas e estados desconhecidos mantêm o erro sem outra solicitação.
- `AIStateMonitor` libera os objetos temporários de Foundation após cada execução de um detector de atividade, inclusive em caso de falha. Os resultados e os caminhos monitorados continuam disponíveis após a liberação.
- Downloads, clima e requisições GitHub usam actors.
- `VideoDownloadFaviconStore` compartilha a solicitação em andamento por host normalizado. Cancelar uma espera não cancela a solicitação compartilhada; seu registro é removido ao concluir, preservando o cache e a ordem das alternativas.
- `FocusModeStatusStore.Reader` reutiliza o JSON analisado enquanto identidade, tamanho e datas de modificação e alteração de estado do arquivo não mudam. Cada consulta continua avaliando a expiração com a hora atual. Durante as consultas, a disponibilidade só é publicada quando muda, para que consultas sem alterações não provoquem atualizações das telas do aplicativo.
- O estado de IA escrito pelos hooks é monitorado por eventos do sistema de arquivos do diretório. Cada fonte de sessão compara o horário de modificação e o tamanho do arquivo local de sessão ou atividade mais recente e reutiliza o cache de análise quando nada mudou.
- A detecção automática lê apenas eventos estruturados, marcadores fixos de estado e metadados de atividade necessários para determinar as tarefas. Não lê prompts nem respostas, e uma falha no analisador de um fornecedor não bloqueia os outros.
- Ao monitorar o Zed e o Delta juntos, o app consulta o orçamento compartilhado uma vez por atualização. As cotas Gemini e Claude/GPT do Antigravity mantêm suas próprias janelas de redefinição e alertas. A cota de conversa comum do Gemini App usa o Cookie da web salvo da conta Google escolhida; o Gemini CLI mantém seu OAuth local. Cotas ausentes nunca são estimadas. Os “Alertas de cota baixa” são temporários e fecham automaticamente. Para manter a cota visível, ative “Informações permanentes de cota” em Ajustes → AI. A opção está disponível para ilhas em posição personalizada e para Modo de recorte ou Posição da câmera com “Ilhas flutuantes no modo recolhido” ativado. A exibição permanente continua ativada quando as tarefas de IA terminam. Os interruptores de cota permanecem desligados sem credenciais de acesso válidas. Instale o aplicativo ou a CLI antes de ativar o monitoramento. Salve os Cookies do site antes de ativar a cota correspondente. O monitoramento e a exibição de Gemini e Claude/GPT no Antigravity continuam separados. Para o Gemini App, salve o Cookie de gemini.google.com/usage de qualquer conta Google que deseja monitorar; o Gemini CLI é independente. Delta e Zed compartilham o orçamento dos modelos hospedados. Em “Zed / Delta”, salve o Cookie de dashboard.zed.dev da conta que você usa no Delta. O novo Cookie substitui o anterior e define a conta monitorada no Zed e no Delta. Configure a troca automática do modo de energia em Ajustes → Estado do sistema e limpeza → Modo de energia.
- Os atrasos de recolhimento usam `Task`s canceláveis e um token de geração para que uma tarefa antiga não oculte uma ilha que já foi reaberta.
- O estado oculto não tem `TimelineView`, temporizador de 60 Hz nem envio contínuo de animações.
- A correspondência de conteúdo salvo das Ações rápidas (`ClipboardAssistantSavedContentMatcher`) roda de forma preguiçosa apenas quando nenhum detector mais específico reivindica o texto copiado, consulta Notas Rápidas e o histórico SQLite na prioridade configurada excluindo correspondências exatas, valida a permissão de Automação antes de ler o Apple Notas em segundo plano para nunca abrir o app nem exibir avisos, e suprime novos disparos via `changeCount` da área de transferência ao copiar o resultado.

## Detecção de mídia

MediaRemote fornece título, capa, progresso e controles. As propriedades de objetos de processo do Core Audio 14.4+ confirmam se uma aplicação tem um fluxo de saída ativo e fornecem uma aplicação alternativa quando os metadados estão ausentes. As listas de processos e o estado de saída usam observadores de propriedades junto com verificação periódica limitada; o conteúdo de áudio nunca é capturado, e nenhuma permissão de Gravação de Tela ou Acessibilidade é solicitada. Fontes pausadas, paradas ou silenciadas não permanecem na área de mídia. Os observadores do Core Audio para a lista de processos e a saída são registrados e removidos em série fora da thread principal, e os resultados de sessões antigas são descartados.

## Gravação e mixagem de aplicações

A gravação de tela e o mixer de volume de aplicações são separados da detecção de metadados. A gravação pede Gravação de Tela e permissões das fontes de microfone/câmera habilitadas, salva a mídia escolhida localmente e gerencia os projetos na pasta de gravação selecionada. O mixer usa taps Core Audio no macOS 14.4+ e exige Gravação de Áudio do Sistema.

O teleprompter de gravação salva um roteiro próprio no Mac. O filtro do ScreenCaptureKit inclui o ID da janela do painel somente com autorização explícita para essa gravação. A captura de janela inclui apenas a janela selecionada.

As exportações GIF de uma ou várias faixas usam `RecordingExportFrameProviding` para ler e compor quadros. `RecordingExportGIFWriter` compartilha o ciclo, o progresso e a finalização; as regras de saída e salvamento permanecem iguais. A compressão GIF usa uma tabela de consulta fixa de 32 KiB para os códigos limitados a 12 bits e mantém a paleta, a duração e as verificações de cancelamento existentes.

A exportação MP4 é concluída mesmo quando o áudio termina antes do vídeo, mantendo toda a duração editada e os intervalos de silêncio.

Trocar o indicador de volume e brilho exige Monitoramento de Entrada e Acessibilidade. Os indicadores do teclado usam Monitoramento de Entrada. O mixer por app usa Gravação de Áudio do Sistema. Confira as permissões e abra os Ajustes do Sistema em Ajustes → Permissões. Os alertas de uso da câmera e do microfone aparecem na ilha recolhida. Os alertas leem apenas o estado de atividade. Um microfone vermelho riscado confirma que a entrada padrão está silenciada. Com o mixer aberto e o controle de silenciamento do microfone ativado, a permissão de microfone já concedida permite ver um medidor horizontal que acende conforme o volume da voz e mantém cinzas as marcas não alcançadas. A captura para ao fechar a página, desativar o controle, silenciar o microfone, bloquear a tela ou revogar a permissão. Nenhum áudio é salvo. O medidor preenche a largura disponível da linha com marcas estreitas. Use o ícone do microfone para silenciar ou reativar o som. O alerta de uso do microfone mostra um ícone branco à esquerda e apenas “Em uso” à direita, sem botão de fechar. Breves interrupções no estado de atividade não repetem o alerta. Quando a ilha está expandida, a confirmação de silenciar ou reativar o microfone aparece dentro dela. O indicador do microfone mostra o estado da entrada: desligada quando silenciada e ligada quando reativada.

## Materiais

Em Ajustes → Geral → Estilo da Dynamic Island, “Aparência da Dynamic Island” oferece “Esqueumórfico” ou “Plano” (padrão); o modo esqueumórfico inclui um temporizador mecânico com tambor metálico graduado e indicador fixo, ajustável por arraste ou rolagem, preservando o formato limpo dos botões com sombreamento vítreo sutil, realces luminosos ao passar o cursor ou ativar e efeito de afundamento ao pressionar; os reflexos permanecem discretos. O tambor não altera a duração enquanto o temporizador está em execução ou pausado. “Limpar Tela” expande o preto do clique até cobrir toda a tela (instantaneamente com Reduzir movimento); “Manter Tela Acordada” esqueumórfico mantém o sol e o texto à esquerda e um fluxo luminoso dourado difuso à direita, com movimento suave contínuo só enquanto ativado e estático com Reduzir movimento.

macOS 26 usa uma única camada SwiftUI `glassEffect`; macOS 14/15 usa uma única camada `NSVisualEffectView`. Reduzir Transparência muda para um fundo opaco. A ilha não empilha várias camadas de desfoque ou material.

Clique duas vezes no conteúdo de um item do histórico da área de transferência para copiá-lo; uma marca de seleção aparece brevemente na linha. Um trackpad Force Touch também pode dar uma resposta tátil suave. Adicionar ou remover um favorito exibe uma breve confirmação no topo, mesmo quando o último favorito desaparece. Notas rápidas usa a mesma seleção de vidro móvel da barra lateral dos Ajustes. Botões de ação planos mostram um fundo e encolhem ao serem pressionados; as porcentagens do mixer sem mudo têm texto com mais contraste. Os filtros da área de transferência ficam no centro da barra de título. No modo Liquid Glass, arrastá-los mostra a mesma refração de cores dos Ajustes. A página aparece ao expandir a ilha e as trocas de módulo mantêm os efeitos de deslizamento e transição gradual. Uma onda suave de cor indica a direção do fluxo de energia no painel da bateria. Com Reduzir Movimento, o fluxo fica parado enquanto as leituras se atualizam e os botões mantêm o fundo de pressão sem mudar de tamanho. Se a busca pelo nome do lugar falhar após obter a localização, o clima mantém as coordenadas; cancelar continua interrompendo a solicitação. Ao carregar mais entradas, a barra de rolagem fica sobre a lista sem reservar uma coluna vazia. Ao mudar de página, a lista volta ao topo. Excluir uma entrada faz com que ela desapareça gradualmente; com Reduzir Movimento, ela some imediatamente.

## Limite de segurança de downloads

Swift inicia `yt-dlp` com `Process.executableURL` e um array de argumentos; a URL sempre é um valor argv separado após `--`. A configuração de execução, os plugins e exec são desativados, os canais de saída são drenados simultaneamente e o progresso é analisado por um marcador JSON.

Uma tarefa só tem sucesso quando o código de saída é 0, o caminho de saída existe e o caminho resolvido permanece no diretório autorizado. Cada tarefa limpa apenas seu próprio diretório temporário com nome UUID.

## Verificações e downloads de atualização

O canal escolhido resolve o código de país da saída pública uma vez por execução e usa Sparkle para obter o appcast assinado da compilação instalada, baixar o ZIP referenciado por HTTPS, verificar as assinaturas EdDSA do arquivo e do feed antes de extrair, substituir a aplicação e reiniciá-la. `CN` começa com Gitee, `update-release` para Release e `preview` para Preview, e tenta o feed GitHub correspondente uma vez; outros códigos começam com GitHub e tentam Gitee uma vez. Uma consulta indisponível mantém Gitee primeiro; cada feed aponta para um ZIP assinado no próprio host. A publicação oferece um appcast por arquitetura junto com `appcast.xml`. Uma instalação de arquitetura única pede o appcast correspondente à sua variante; uma x86_64 executada por tradução pede `arm64`, portanto não é substituída pela compilação universal. Uma instalação universal conta as variantes no próprio executável e mantém `appcast.xml`, que também atende aplicações anteriores às atualizações por arquitetura. Alterar o ajuste afeta verificações automáticas e manuais e redefine o próximo ciclo do Sparkle. A chave pública incorporada não contém informações de conta; a chave privada fica no chaveiro macOS do responsável pela publicação ou em um arquivo privado protegido separadamente.
