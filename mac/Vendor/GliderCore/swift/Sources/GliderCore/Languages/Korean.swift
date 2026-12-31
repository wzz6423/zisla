extension Language {
    /// Endings are attached ("삭제해줘", "삭제하기") and words are often written
    /// together ("전체삭제"), so most are `parts`: the stem without its ending.
    static let korean = Language(
        code: "ko",
        attachesEndings: true,
        // Not "어": it is also a hesitation.
        answers: AnswerWords(
            yes: ["네", "네네", "넵", "예", "응", "그래", "그래요", "맞아", "맞아요", "맞습니다", "좋아", "좋아요", "확인"],
            no: ["아니", "아니요", "아니오", "아뇨", "아냐", "아니야", "싫어", "싫어요", "취소", "취소해", "취소해줘"],
            stop: [
                "멈춰", "멈춰줘", "멈춰요", "멈춰주세요", "그만", "그만해", "그만해줘", "그만하세요", "중지", "중지해", "중지해줘", "정지", "정지해",
                "잠깐", "잠깐만", "잠깐만요", "취소", "취소해", "취소해줘",
            ]
        ),
        apps: AppRequestWords(
            open: [
                "열어", "열기", "열자", "열어라", "띄워", "띄우기", "실행", "실행해", "실행하기", "실행시켜", "시작해",
                "로 가", "로 이동", "로 이동해", "로 전환", "로 전환해",
            ],
            quit: ["종료", "종료해", "종료하기", "종료시켜", "닫아", "닫기"],
            turnOn: ["켜", "켜기", "켜라"],
            turnOff: ["꺼", "끄기", "꺼라"],
            endings: [
                "줘", "줘요", "주세요", "주라", "줄래", "줄래요", "줄 수 있어", "줄 수 있어요", "줄 수 있을까", "주실래요", "주시겠어요",
                "주십시오", "봐", "봐요", "보자", "요", "부탁해", "부탁해요", "부탁드려요",
            ],
            fillers: ["좀", "한번", "한 번", "빨리", "얼른", "지금", "바로", "다시"],
            particles: ["을", "를", "으로", "으", "로"],
            kinds: ["앱", "어플", "어플리케이션", "애플리케이션", "프로그램", "브라우저"],
            nicknames: [
                "사파리": "safari", "브라우저": "safari", "파인더": "finder", "메일": "mail", "이메일": "mail", "설정": "system settings",
                "시스템 환경설정": "system settings", "달력": "calendar", "앱스토어": "app store", "페이스타임": "facetime", "엑스코드": "xcode",
                "크롬": "google chrome", "구글 크롬": "google chrome", "파이어폭스": "firefox", "엣지": "microsoft edge", "아크": "arc",
                "웨일": "whale", "네이버 웨일": "whale", "슬랙": "slack", "디스코드": "discord", "텔레그램": "telegram", "카톡": "kakaotalk",
                "카카오톡": "kakaotalk", "라인": "line", "왓츠앱": "whatsapp", "줌": "zoom.us", "팀즈": "microsoft teams",
                "노션": "notion", "옵시디언": "obsidian", "피그마": "figma", "커서": "cursor", "깃허브": "github desktop",
                "비주얼 스튜디오 코드": "visual studio code", "브이에스코드": "visual studio code", "엑셀": "microsoft excel",
                "워드": "microsoft word", "파워포인트": "microsoft powerpoint", "피피티": "microsoft powerpoint", "아웃룩": "microsoft outlook",
                "키노트": "keynote", "페이지스": "pages", "넘버스": "numbers", "스포티파이": "spotify", "포토샵": "adobe photoshop",
                "원패스워드": "1password", "제드": "zed",
            ]
        ),
        clicks: ClickWords(
            after: [
                "눌러줘", "눌러 줘", "눌러줘요", "눌러주세요", "눌러 주세요", "눌러", "클릭해줘", "클릭해 줘", "클릭해주세요",
                "클릭해 주세요", "클릭해", "클릭", "탭해줘", "탭해 줘", "탭해주세요", "탭해 주세요",
            ],
            endings: ["을", "를"], kinds: ["버튼", "링크", "탭"]
        ),
        sounds: hangulSounds,
        spelledOut: [
            "a": ["에이"], "b": ["비"], "c": ["씨", "시"], "d": ["디"], "e": ["이"], "f": ["에프"], "g": ["지"], "h": ["에이치"],
            "i": ["아이"], "j": ["제이"], "k": ["케이"], "l": ["엘"], "m": ["엠"], "n": ["엔"], "o": ["오"], "p": ["피"], "q": ["큐"],
            "r": ["알"], "s": ["에스"], "t": ["티"], "u": ["유"], "v": ["브이"], "w": ["더블유"], "x": ["엑스"], "y": ["와이"],
            "z": ["지", "제트"], "0": ["제로", "영", "공"], "1": ["원", "일"], "2": ["투", "이"], "3": ["쓰리", "삼"], "4": ["포", "사"],
            "5": ["파이브", "오"], "6": ["식스", "육"], "7": ["세븐", "칠"], "8": ["에잇", "에이트", "팔"], "9": ["나인", "구"],
        ],
        safety: SafetyWords(
            acts: [
                // "삭제된 항목" is a folder, "지우개" a drawing tool.
                .delete: WordList(
                    parts: ["삭제", "제거", "지우기", "지우고", "지울", "지워", "비우기", "비우고", "비워", "버리기", "버려", "폐기", "덮어쓰", "덮어써"],
                    except: ["삭제된", "삭제됨", "제거된", "제거됨", "지워진", "문제거리"]
                ),
                .uninstall: WordList(parts: ["설치 제거", "앱 제거", "언인스톨"]),
                // "포맷" alone is the Format menu.
                .reset: WordList(parts: ["초기화", "재설정", "리셋", "포맷하", "포맷해", "디스크 포맷"]),
                // "내보내기" is Export, "보내는 사람" the sender.
                .send: WordList(
                    parts: ["보내", "전송", "발송"],
                    except: ["내보내", "보내는", "전송된", "전송됨", "발송된", "발송됨"]
                ),
                // "등록" is the button under a comment. "게시판" and "게시물" are
                // a board and what is on it.
                .publish: WordList(
                    parts: ["제출", "게시", "등록", "발행"],
                    except: ["게시판", "게시물", "게시글", "게시된", "게시됨", "등록된", "등록됨", "등록일", "등록정보", "등록 정보"]
                ),
                .pay: WordList(
                    parts: ["결제", "구매", "구입", "주문", "지불", "송금", "이체"],
                    except: ["결제 내역", "결제내역", "구매 내역", "구매내역", "주문 내역", "주문내역", "이체 내역", "이체내역"]
                ),
                // Not "확인": it is the OK button.
                // "해지" is also an ending ("편해지다"): whole words only.
                .agree: WordList(words: ["해지", "해지하기", "해지해", "해지해줘"], parts: ["확정", "탈퇴"]),
                .quit: WordList(parts: ["종료"], except: ["종료일", "종료 시간", "종료된", "종료됨"]),
                .signOut: WordList(parts: ["로그아웃", "로그 아웃"]),
            ],
            trash: WordList(parts: ["휴지통"]),
            changes: [
                .defaultApp: WordList(parts: ["기본으로", "기본 브라우저", "기본 앱", "기본앱"]),
                .permission: WordList(parts: ["허용", "승인", "권한 부여"], except: ["허용된", "허용됨", "승인된", "승인됨"]),
                .install: WordList(parts: ["설치"], except: ["설치된", "설치됨"]),
            ],
            asksForChange: [
                .defaultApp: WordList(parts: ["기본"]),
                .permission: WordList(parts: ["허용", "승인", "권한", "수락", "동의"]),
                .install: WordList(parts: ["설치", "업데이트", "업그레이드"]),
            ],
            // The verb comes last: "허용 안 함", "허용하지 않음".
            refuses: WordList(words: ["안 함", "안함"], parts: ["않음", "않기", "거부", "나중에"]),
            useApp: UseApp(after: ["사용", "사용하기"], asked: WordList(parts: ["사용"])),
            dialogRisks: WordList(
                parts: [
                    "삭제", "제거", "지우", "지워", "지울", "휴지통", "비우", "비워", "폐기", "버리", "버려", "덮어쓰", "덮어써", "대치", "초기화", "재설정",
                    "영구", "유실", "손실", "잃", "사라집", "되돌릴 수 없", "취소할 수 없", "복구할 수 없", "실행 취소할 수",
                    "보내", "전송", "결제", "구매", "송금", "이체", "게시", "제출", "로그아웃", "시스템 종료", "재시동", "재시작",
                ],
                except: ["내보내"]
            ),
            // Not every "취소": "주문 취소" is what such a dialog is about.
            backsOut: WordList(
                exact: ["취소", "닫기", "아니요", "아니오", "뒤로", "뒤로 가기", "저장", "저장하기", "도움말", "더 알아보기", "자세히 보기"],
                words: ["안 함", "안함", "유지"],
                parts: ["않음", "않기", "나중에"]
            ),
            losesWork: WordList(exact: ["저장 안 함", "저장 안함", "저장안함", "저장하지 않음", "저장하지 않기"]),
            secretFields: WordList(parts: ["비밀번호", "암호", "패스워드"]),
            chatOrMailApps: WordList(parts: ["메일", "메시지", "카카오톡", "kakaotalk"]),
            terminalApps: WordList(parts: ["터미널"])
        )
    )
}
