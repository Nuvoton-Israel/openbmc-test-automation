# Jenkins + MCP + WSL：OpenBMC 自動化測試環境

本文件說明 Intel BHS（BNC/AVC，NPCM845 BMC）OpenBMC 自動化測試環境的架構與建置步驟：

- AI agent（VS Code Copilot）透過 **Jenkins MCP server** 建立、觸發 Jenkins job 並查詢結果。
- Jenkins job 透過 **WSL 上的 inbound agent** 執行 openbmc-test-automation（Robot Framework）。
- 測試結果由 Robot Framework plugin 發布，並以 Robot Framework email 範本寄送報告。

本文件寫給人和 AI agent 共同使用。各步驟需要的帳號、權限與機密由人提供，**不要把 token、密碼或 agent secret 寫進 repo 或貼到聊天中**。

---

## 1. 架構

```
 ┌──────────────┐  MCP (HTTP + Basic auth)   ┌──────────────────────────────┐
 │ VS Code      │ ─────────────────────────▶ │ Jenkins controller           │
 │ Copilot agent│                            │ http://172.19.1.23/ (Docker) │
 └──────────────┘                            │  - MCP Server plugin         │
                                             │    /mcp-server/mcp           │
                                             │  - Robot Framework plugin    │
                                             │  - Email Extension plugin    │
                                             └──────────────▲───────────────┘
                                                            │ WebSocket（由 agent 主動連入）
 ┌──────────────────────────────────────────────────────────┴───────────────┐
 │ Windows PC → WSL2 Ubuntu 24.04                                            │
 │  - systemd user service: jenkins-agent.service（label: crb-lab）          │
 │  - ~/openbmc-test-automation（測試 repo checkout）                        │
 │  - ~/.venv-obmc（Robot Framework venv）                                   │
 └──────────────────────────────────────┬────────────────────────────────────┘
                                        │ Redfish / SSH / IPMI
                          ┌─────────────┴─────────────┐
                          │ BMC：BNC 10.11.161.136     │
                          │      AVC 10.11.161.131     │
                          └───────────────────────────┘
```

**為什麼 agent 要放在 WSL：** Jenkins controller（172.19.1.23）連不到實驗室 BMC 網段 10.11.161.x，也連不到 WSL 的 NAT IP；WSL 則能同時連到 Jenkins 和 BMC。因此使用 **inbound agent + WebSocket**，由 WSL 主動連到 Jenkins，不需開任何進入 WSL 的 port。

---

## 2. Jenkins controller 需求

| 項目 | 用途 |
|---|---|
| MCP Server plugin | 提供 `http://<jenkins>/mcp-server/mcp`，讓 AI agent 操作 Jenkins |
| Pipeline（workflow-aggregator） | Pipeline job |
| Credentials + Credentials Binding | 存 BMC 帳密（`withCredentials`） |
| Robot Framework plugin | `robot(...)` 發布結果、`ROBOT_*` token |
| Email Extension（email-ext）+ Token Macro | `emailext` 寄送報告 |
| JUnit | 發布 `xunit.xml` |

### 2.1 Jenkins 帳號與權限

- 為 AI agent 建立一個 Jenkins 使用者（本環境為 `copilot`），產生 **API token**（使用者 → Security → API Token）。
- 最少權限：Overall/Read、Job/Read、Job/Build、Job/Create、Agent/Read、Queue 讀取。
- 若希望 agent 可以**讀取或修改既有 job 的設定**，需再給 Job/ExtendedRead 與 Job/Configure。本環境未給這兩項，所以 `jenkins_get_job_config` 會回 403，既有 job 的 pipeline 需由人在 UI 貼上（見第 6 節）。

### 2.2 BMC 帳密 credential

Manage Jenkins → Credentials → System → Global → **Username with password**：

- ID：`bhs-bmc-root`
- Username / Password：BMC 帳密（由負責人提供）

### 2.3 Email 範本

報告使用 [robot-framework-email-template](https://github.com/mustafa-masetic/robot-framework-email-template)（MIT）。repo 內有一份副本：`jenkins/templates/robot_framework_template.groovy`。

範本**必須放在 `$JENKINS_HOME/email-templates/`**。若從 job workspace 載入（`template="./templates/..."`），email-ext 會在 Groovy sandbox 中執行範本，並出現：

```
Scripts not permitted to use method jenkins.model.HistoricalBuild getResult
```

安裝方式（Jenkins 跑在 Docker，需要 controller 上的 root 或 docker 權限）：

```bash
docker cp robot_framework_template.groovy <jenkins-container>:/var/jenkins_home/email-templates/
```

Pipeline 以名稱引用：`body: '''${SCRIPT, template="robot_framework_template.groovy"}'''`。

SMTP 在 Manage Jenkins → System → Extended E-mail Notification 設定。

---

## 3. VS Code 設定 Jenkins MCP server

在 VS Code 使用者層級的 `mcp.json`（Windows：`%APPDATA%\Code\User\mcp.json`）加入：

```json
{
  "servers": {
    "jenkins": {
      "type": "http",
      "url": "http://172.19.1.23/mcp-server/mcp",
      "headers": {
        "Authorization": "Basic ${input:jenkins-basic-auth}"
      }
    }
  },
  "inputs": [
    {
      "id": "jenkins-basic-auth",
      "type": "promptString",
      "description": "Jenkins credential: base64 of <username>:<API token>",
      "password": true
    }
  ]
}
```

- 第一次啟動 server 時 VS Code 會詢問 `jenkins-basic-auth`，請輸入 `base64("<username>:<API token>")`。值存在 VS Code secret storage，不會寫進檔案。
  PowerShell 產生方式：`[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('copilot:<API token>'))`
- 啟動後，agent 會看到 `jenkins_list_jobs`、`jenkins_trigger_build`、`jenkins_get_build`、`jenkins_get_build_log`、`jenkins_create_job`、`jenkins_list_nodes` 等工具。
- 檢查：請 agent 執行 `jenkins_list_nodes`，應能看到 `crb-lab`。

---

## 4. WSL 端建置

以下在 WSL2 Ubuntu 24.04、一般使用者（例：`kwliu`）下執行。路徑以 `$HOME` 表示。

### 4.1 啟用 systemd

`/etc/wsl.conf`：

```ini
[boot]
systemd=true
```

在 Windows 執行 `wsl --shutdown` 後重新開啟 WSL。

### 4.2 套件與測試 repo

```bash
sudo apt update
sudo apt install -y openjdk-21-jre-headless git python3-venv ipmitool curl

git clone git@github.com:Nuvoton-Israel/openbmc-test-automation.git ~/openbmc-test-automation
cd ~/openbmc-test-automation
git checkout bnc-redfish          # BHS 測試所在的 branch

python3 -m venv ~/.venv-obmc
~/.venv-obmc/bin/pip install -r requirements.txt   # 至少需要下表套件
```

本環境已驗證的版本：

| 套件 | 版本 |
|---|---|
| robotframework | 7.2.2 |
| robotframework-requests | 0.9.7 |
| robotframework-sshlibrary | 3.8.0 |
| robotframework-scplibrary | 1.2.0 |
| robotframework-jsonlibrary | 0.5 |
| robotframework-httplibrary | 0.4.2 |
| redfish / redfishtool | 3.4.2 / 1.1.8 |
| paramiko | 5.1.0 |

確認 WSL 能連到 BMC：`curl -sk -u <user>:<pass> https://10.11.161.136/redfish/v1 -o /dev/null -w '%{http_code}\n'`（應為 200）。

### 4.3 在 Jenkins 建立 agent node

Manage Jenkins → Nodes → New Node（Permanent Agent）：

- Name：`crb-lab`（其他人請用自己的名稱）
- Labels：`crb-lab`（pipeline 用 `agent { label 'crb-lab' }`）
- Remote root directory：`/home/<user>/jenkins-agent`
- Launch method：**Launch agent by connecting it to the controller**

儲存後，在 node 頁面取得 **secret**。

### 4.4 安裝 agent 並設為 systemd user service

```bash
mkdir -p ~/jenkins-agent && cd ~/jenkins-agent
curl -sO http://172.19.1.23/jnlpJars/agent.jar
# 把 node 頁面的 secret 存成檔案（不要放進 repo）
printf '%s' '<secret>' > agent-secret && chmod 600 agent-secret
```

`~/.config/systemd/user/jenkins-agent.service`：

```ini
[Unit]
Description=Jenkins inbound agent crb-lab
After=network.target

[Service]
Type=simple
WorkingDirectory=%h/jenkins-agent
ExecStart=/usr/bin/java -jar %h/jenkins-agent/agent.jar -url http://172.19.1.23/ -secret @%h/jenkins-agent/agent-secret -name crb-lab -webSocket -workDir %h/jenkins-agent
Restart=always
RestartSec=10

[Install]
WantedBy=default.target
```

```bash
systemctl --user daemon-reload
systemctl --user enable --now jenkins-agent
systemctl --user status jenkins-agent
sudo loginctl enable-linger $USER    # 建議：沒有開啟 WSL 終端機時 service 也持續執行
```

Jenkins 上的 `crb-lab` 應顯示 Online。注意：Windows 休眠或 WSL 被關閉時 agent 會離線；`wsl --shutdown` 後需要重新開啟 WSL。

> 本環境的 Jenkins 使用 HTTP。agent secret 與 API token 在 HTTP 上是明文傳送，若網路不可信，建議改用 HTTPS。

---

## 5. 測試 repo 內容

| 路徑 | 說明 |
|---|---|
| `data/BNC.py`、`data/AVC.py` | 各板的 Robot 變數（chassis ID、sensor 列表、PECI/MCTP 裝置等） |
| `test_lists/BNC/REDFISH_CI`、`test_lists/AVC/REDFISH_CI` | Redfish 測試清單（read-mostly，不重開 BMC） |
| `test_lists/BNC/INTEL_CI`、`test_lists/AVC/INTEL_CI` | Intel 平台功能測試（PECI、MCTP over I3C/PCIe、SPDM、I3C、Node Manager、Intel IPMI…），host 需開機 |
| `oem/intel/` | Intel 功能測試 suite |
| `jenkins/bhs.Jenkinsfile` | BNC 和 AVC 共用的 pipeline |
| `jenkins/templates/` | Email 範本副本與授權 |

測試清單命名方式與 upstream 一致（`HW_CI`、`BMC_WEB_CI`…），依測試目的命名。

手動執行（不經 Jenkins）：

```bash
cd ~/openbmc-test-automation
~/.venv-obmc/bin/robot -v OPENBMC_HOST:10.11.161.136 -v OPENBMC_USERNAME:<user> \
    -v OPENBMC_PASSWORD:<pass> -v REDFISH_SUPPORT_TRANS_STATE:1 \
    -d results/manual -A test_lists/BNC/REDFISH_CI
```

`-A`（argument file）必須是最後一個選項。

---

## 6. Jenkins job

### 6.1 Pipeline 流程（`jenkins/bhs.Jenkinsfile`）

1. **Check test environment**：清掉上次的 `results/`，確認 `data/<TARGET>.py`、要執行的 test list 與 robot 存在。
2. **Redfish CI**：`test_lists/<TARGET>/REDFISH_CI`（`RUN_REDFISH`）。
3. **Intel CI**：`test_lists/<TARGET>/INTEL_CI`（`RUN_INTEL`）。
4. **Merge results**：用 `rebot` 合併成一份 `results/output.xml`、`log.html`、`report.html`、`xunit.xml`。
5. **post**：發布 JUnit、封存結果、Robot plugin（100% 才算 SUCCESS，否則 UNSTABLE），有結果才寄信。

設計重點：

- Job **直接使用 WSL 上既有的 checkout**（`REPO=/home/<user>/openbmc-test-automation`）和 venv（`VENV=~/.venv-obmc`），不在 Jenkins 上 clone。要更新測試，在 WSL `git pull` 即可。
- `robot` 加 `--nostatusrc`：測試失敗不會讓 stage 失敗，由 Robot plugin 依 pass 率判定 UNSTABLE；只有 Robot 本身錯誤才會讓 build FAILED。
- BMC 帳密由 `withCredentials` 注入，並 `set +x`，不會出現在 console。
- 新 job 第一次 build 時，參數尚未匯出到環境變數，因此 `environment {}` 由 `params` 設定 `TARGET`、`OPENBMC_HOST`、`ROBOT_EXTRA_ARGS`。
- BNC 與 AVC 共用同一份 script，預設值由 job 名稱決定：名稱含 `-avc-` 時為 `AVC` / `10.11.161.131`，否則為 `BNC` / `10.11.161.136`。

### 6.2 參數

| 參數 | 說明 |
|---|---|
| `OPENBMC_HOST` | BMC IP |
| `TARGET` | `BNC` / `AVC`，選擇 `data/` 與 `test_lists/` |
| `RUN_REDFISH`、`RUN_INTEL` | 要執行的測試清單（預設都開啟） |
| `ROBOT_EXTRA_ARGS` | 額外 robot 選項，例如 `--test *Login*And*Logout`、`--dryrun`、`-v VM_IMAGE_URL:https://…/x.iso` |
| `BMC_CREDENTIALS_ID` | 預設 `bhs-bmc-root` |
| `EMAIL_TO` | 收件人，空白表示不寄信 |

### 6.3 建立 job

- **AI agent 透過 MCP 建立：** 把 `jenkins/bhs.Jenkinsfile` 內容做 XML escape，放進 Pipeline job 的 `config.xml`，再呼叫 `jenkins_create_job`：

  ```xml
  <?xml version='1.1' encoding='UTF-8'?>
  <flow-definition plugin="workflow-job">
    <description>…</description>
    <definition class="org.jenkinsci.plugins.workflow.cps.CpsFlowDefinition" plugin="workflow-cps">
      <script><!-- XML-escaped Jenkinsfile --></script>
      <sandbox>true</sandbox>
    </definition>
  </flow-definition>
  ```

  可用 Python `xml.sax.saxutils.escape()` 產生。
- **人在 UI 建立或更新：** New Item → Pipeline → Pipeline script，貼上 `jenkins/bhs.Jenkinsfile`。

目前的 job：

- [intel-bhs-bnc-openbmc-test](http://172.19.1.23/job/intel-bhs-bnc-openbmc-test/)
- [intel-bhs-avc-openbmc-test](http://172.19.1.23/job/intel-bhs-avc-openbmc-test/)

### 6.4 觸發與查看結果

- **MCP：** `jenkins_trigger_build`（job 有參數時要帶 `parameters`，否則可能回 400）→ `jenkins_list_builds` / `jenkins_get_build` → `jenkins_get_build_log`（大型 log 用 `tail`）。
- 本機結果：`~/jenkins-agent/workspace/<job>/results/`。
- 網頁：`<build URL>/robot/`。

---

## 7. 給 AI agent 的建置清單

依序執行，每一步都先確認結果再往下：

1. 向使用者確認：Jenkins URL、Jenkins 使用者與 API token（由使用者自行輸入到 VS Code prompt）、agent node 名稱與 secret、BMC IP 與帳密 credential ID、收件人。
2. 依第 3 節設定 `mcp.json`，用 `jenkins_list_nodes` 驗證 MCP 連線。
3. 依第 4 節在 WSL 安裝套件、clone repo、建立 venv，並用 `curl` 確認 WSL 能連到 BMC。
4. 請使用者在 Jenkins 建立 node，拿到 secret 後依 4.4 安裝 service，並確認 node Online。
5. 確認 Jenkins 有 `bhs-bmc-root` credential，且 email 範本已安裝在 `$JENKINS_HOME/email-templates/`（第 2 節，需要管理員）。
6. 用第 6.3 節建立 job，先以 `EMAIL_TO=<自己的信箱>`、`ROBOT_EXTRA_ARGS=--test *Login*And*Logout` 跑一次小測試，確認 build、Robot 結果與 email 都正常。
7. 再用完整參數執行，並把結果回報給使用者。

### 注意事項

- **不要**把 token、密碼、agent secret 寫入 repo、job script 或聊天內容。
- Intel CI 中有會改變 BMC 狀態的測試（例如透過 Redfish 停用再啟用 IPMI over LAN）；在共用的板子上執行前，請先確認沒有人正在使用。
- 若 SMTP debug 開啟，build console 會包含整封信；查 log 時請用 `tail` 或搜尋，避免大量輸出。

---

## 8. 疑難排解

| 現象 | 原因 / 處理 |
|---|---|
| `jenkins_get_job_config` 回 403 | MCP 使用的 Jenkins 帳號沒有 Job/ExtendedRead；改由人在 UI 修改，或請管理員給權限 |
| `jenkins_trigger_build` 回 400 | 參數化 job 需要帶 `parameters` |
| 第一次 build：`TARGET: parameter not set` | 新 job 的參數尚未成為環境變數；請使用 `environment {}` 由 `params` 設定的版本 |
| Email 出現 `Scripts not permitted to use method … getResult` | 範本從 workspace 載入而進了 sandbox；請安裝到 `$JENKINS_HOME/email-templates/` 並以名稱引用 |
| `crb-lab` offline | WSL 未執行或 service 停止：`systemctl --user status jenkins-agent`、`journalctl --user -u jenkins-agent` |
| `[ ERROR ] Suite … contains no tests matching name …` | `--test` 名稱不符；Robot 名稱可用 `*` 萬用字元，例如 `--test *Login*And*Logout` |
| Robot 回傳 252 | 選項錯誤；`-A` 必須是最後一個選項 |
