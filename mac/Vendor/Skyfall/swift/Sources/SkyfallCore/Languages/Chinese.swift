extension Language {
    /// Traditional and Simplified, as both are "zh" and share many words. Nothing
    /// separates words, so most are `parts`. Buttons are worded as macOS words them,
    /// Traditional first. Requests are read for safety only: the rules that open and
    /// quit apps know no Chinese verb yet.
    static let chinese = Language(
        code: "zh",
        attachesEndings: true,
        answers: AnswerWords(
            yes: ["是", "是的", "對", "对", "好", "好的", "可以", "確定", "确定", "確認", "确认", "沒錯", "没错"],
            no: ["不", "不是", "不要", "不用", "不行", "不可以", "不對", "不对", "不好", "否", "取消", "算了"],
            stop: [
                "停", "停止", "停下", "停下来", "停下來", "快停下", "别动", "別動", "暂停", "暫停", "等一下", "等等", "取消", "算了",
            ]
        ),
        apps: AppRequestWords(kinds: ["應用程式", "应用程序", "應用", "应用", "瀏覽器", "浏览器"]),
        safety: SafetyWords(
            acts: [
                // "最近刪除" is a folder. "清除" is both Clear and Erase.
                .delete: WordList(
                    parts: [
                        "刪除", "删除", "刪掉", "删掉", "移除", "清除", "清空", "清倒", "抹除", "抹掉", "擦除", "丟掉", "丢掉", "丟到垃圾桶",
                        "移到垃圾桶", "移到废纸篓", "刪了", "删了", "扔掉", "扔到", "扔进", "覆寫", "覆盖", "捨棄", "放弃更改",
                    ],
                    except: ["已刪除", "已删除", "最近刪除", "最近删除", "已移除", "已清除", "清除搜尋", "清除搜索", "清除格式"]
                ),
                .uninstall: WordList(parts: ["解除安裝", "反安裝", "卸載", "卸载"]),
                // "還原" is Undo in Traditional, "还原" Reset in Simplified. "格式化" is not
                // the Format menu ("格式").
                .reset: WordList(parts: ["重置", "重設", "重设", "还原", "格式化", "恢復原廠", "恢复出厂"], except: ["已还原"]),
                // "送出" is also Submit. "寄給我的郵件" is mail I got, but "寄給我的主管" sends
                // something to my boss: only whole phrases are left out.
                .send: WordList(
                    parts: ["傳送", "发送", "發送", "寄出", "寄送", "送出", "傳給", "寄給", "發給", "发给", "寄给",
                        "發訊息", "傳訊息", "发消息", "发信息", "发短信", "發郵件", "发邮件",
                    ],
                    except: [
                        "已傳送", "已发送", "已發送", "已寄出", "已送出", "傳送門", "寄送地址", "寄送方式", "傳送時間", "发送时间",
                        "寄給我的郵件", "寄給我的信件", "發給我的郵件", "發給我的訊息", "發給我的檔案", "發給我的照片",
                        "傳給我的訊息", "傳給我的檔案", "傳給我的照片", "寄给我的邮件", "发给我的邮件",
                        "发给我的消息", "发给我的文件", "发给我的照片",
                    ]
                ),
                // "貼文" is a post, "提交紀錄" the history of commits.
                .publish: WordList(
                    parts: ["送出", "提交", "發布", "發佈", "发布", "發表", "发表", "張貼", "发帖", "發文", "刊登"],
                    except: [
                        "已送出", "已提交", "提交紀錄", "提交記錄", "提交记录", "已發布", "已發佈", "已发布", "發布日期", "發佈日期", "发布日期",
                        "發布時間", "發佈時間", "发布时间", "發布於", "發佈於", "发布于", "發表於", "发表于", "已發表", "已发表",
                    ]
                ),
                // "支付宝" is an app. "买" alone is also in "买家" (buyer) and in names.
                // "预订" is a button, but "酒店预订" a section of a site.
                .pay: WordList(
                    words: ["預訂", "预订"],
                    parts: [
                        "付款", "支付", "購買", "购买", "結帳", "結賬", "结账", "下單", "下单", "訂購", "订购", "轉帳", "轉賬", "转账", "匯款",
                        "汇款", "儲值", "充值", "付費", "付费", "買單", "买单", "買這", "买这", "買下", "买下", "買一", "买一", "幫我買", "帮我买",
                        "我要買", "我要买", "立即預訂", "立即预订", "確認預訂", "确认预订",
                    ],
                    except: [
                        "已付款", "已付費", "已付费", "付款紀錄", "付款記錄", "付款记录", "付款日期", "付款方式", "支付宝", "支付寶", "支付方式", "已購買", "已购买",
                        "購買紀錄", "購買記錄", "购买记录", "轉帳紀錄", "轉帳記錄", "转账记录",
                    ]
                ),
                // Not "確定" or "確認": they are the OK button. "确认收货" (received) lets
                // the shop have the money.
                .agree: WordList(parts: [
                    "確認訂單", "确认订单", "確認收貨", "确认收货", "取消訂閱", "取消订阅", "退訂", "退订", "解約", "解约", "註銷", "注销",
                ]),
                // "結束" is Quit, but also ends a call or an edit.
                .quit: WordList(
                    parts: ["結束", "退出"],
                    except: ["已結束", "結束時間", "結束日期", "結束於", "結束通話", "結束編輯", "退出全屏", "退出全螢幕", "退出登录", "退出登錄"]
                ),
                .signOut: WordList(parts: ["登出", "退出登录", "退出登錄"], except: ["已登出"]),
            ],
            trash: WordList(parts: ["垃圾桶", "废纸篓", "回收站", "資源回收筒"]),
            changes: [
                .defaultApp: WordList(parts: ["設為預設", "設定為預設", "預設瀏覽器", "设为默认", "设定为默认", "设置为默认", "默认浏览器"]),
                .permission: WordList(
                    parts: ["允許", "允许", "授權", "授权", "同意"],
                    except: ["已允許", "已允许", "已授權", "已授权", "已同意"]
                ),
                .install: WordList(parts: ["安裝", "安装"], except: ["已安裝", "已安装", "解除安裝", "反安裝"]),
            ],
            asksForChange: [
                .defaultApp: WordList(parts: ["預設", "默认"]),
                .permission: WordList(parts: [
                    "允許", "允许", "授權", "授权", "同意", "接受", "批准", "核准", "權限", "权限",
                ]),
                .install: WordList(parts: ["安裝", "安装", "更新", "升級", "升级"], except: ["解除安裝", "反安裝"]),
            ],
            refuses: WordList(parts: [
                "不允許", "不允许", "不同意", "不安裝", "不安装", "拒絕", "拒绝", "稍後", "稍后", "以後", "以后",
            ]),
            useApp: UseApp(before: ["使用"], asked: WordList(parts: ["使用"])),
            dialogRisks: WordList(parts: [
                "刪除", "删除", "移除", "清除", "清空", "清倒", "抹除", "抹掉", "擦除", "垃圾桶", "废纸篓", "覆寫", "覆盖", "取代", "替换",
                "捨棄", "放弃", "重置", "重設", "重设", "还原", "解除安裝", "卸载", "永久", "無法還原", "無法復原", "無法回復",
                "无法撤销", "不能撤销", "不可撤销", "遺失", "失去", "丢失", "傳送", "发送", "發送", "送出", "提交", "發布", "發佈", "发布",
                "付款", "支付", "購買", "购买", "轉帳", "转账", "登出", "退出登录", "關機", "关机", "關閉此mac", "重新開機", "重新啟動",
                "重启", "重新启动",
            ]),
            // Not every "取消": "取消訂閱" is what such a dialog is about.
            backsOut: WordList(
                exact: [
                    "取消", "關閉", "关闭", "不要", "否", "返回", "上一步", "儲存", "保存", "存储", "保留", "兩者皆保留", "保留两者",
                    "輔助說明", "帮助", "更多資訊", "更多信息",
                ],
                parts: ["不允許", "不允许", "稍後", "稍后", "以後", "以后"]
            ),
            losesWork: WordList(exact: ["不儲存", "不要儲存", "不保存", "不存储"]),
            secretFields: WordList(parts: ["密碼", "密码", "通行碼", "口令"]),
            // Whole names: "系统信息" is System Information.
            chatOrMailApps: WordList(
                words: ["訊息", "信息", "line", "qq", "lark"],
                parts: ["郵件", "邮件", "微信", "wechat", "釘釘", "钉钉", "dingtalk", "飛書", "飞书"]
            ),
            terminalApps: WordList(parts: ["終端", "终端"])
        )
    )
}
