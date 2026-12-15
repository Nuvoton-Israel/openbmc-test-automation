// Intel BHS Beechnut City (BNC) board with an NPCM845 BMC.
//
// Runs on the crb-lab agent against the openbmc-test-automation checkout in
// REPO, then merges the results into a single Robot report:
//   1. Redfish phase 1 (test_lists/BNC/redfish_phase1)
//   2. Intel platform features (test_lists/BNC/intel_features); the host
//      must be powered on.
// The BMC login comes from the "Username with password" credential in
// BMC_CREDENTIALS_ID.

def runRobot(String name, String list) {
    def rc = sh(returnStatus: true, script: """
        set +x
        cd "\$REPO"
        "\$VENV/bin/robot" -v "OPENBMC_HOST:\$OPENBMC_HOST" \
            -v "OPENBMC_USERNAME:\$BMC_USER" -v "OPENBMC_PASSWORD:\$BMC_PASS" \
            -v REDFISH_SUPPORT_TRANS_STATE:1 \
            -d "\$WORKSPACE/results/${name}" --nostatusrc \
            \$ROBOT_EXTRA_ARGS --argumentfile "test_lists/\$TARGET/${list}"
    """)
    if (rc != 0) {
        error("robot ${list} exited with ${rc}")
    }
}

pipeline {
    agent { label 'crb-lab' }

    parameters {
        string(name: 'OPENBMC_HOST', defaultValue: '10.11.161.136',
               description: 'BMC IP or hostname (BNC = 10.11.161.136)')
        string(name: 'TARGET', defaultValue: 'BNC',
               description: 'Selects data/<TARGET>.py and test_lists/<TARGET>/')
        booleanParam(name: 'RUN_REDFISH', defaultValue: true,
                     description: 'Run test_lists/<TARGET>/redfish_phase1')
        booleanParam(name: 'RUN_INTEL', defaultValue: true,
                     description: 'Run test_lists/<TARGET>/intel_features')
        string(name: 'ROBOT_EXTRA_ARGS', defaultValue: '',
               description: 'Extra robot options, e.g. "--dryrun" or "-v VM_IMAGE_URL:https://server/x.iso"')
        string(name: 'BMC_CREDENTIALS_ID', defaultValue: 'bhs-bmc-root',
               description: 'Jenkins "Username with password" credential for the BMC')
        string(name: 'EMAIL_TO', defaultValue: 'CHLI30@nuvoton.com, CYHUANG2@nuvoton.com, HWCHANG2@nuvoton.com, JJLIU0@nuvoton.com, KFLIN@nuvoton.com, KFTING@nuvoton.com, KWLIU@nuvoton.com, PCWEI@nuvoton.com, XRLI@nuvoton.com, YSCHU@nuvoton.com, YXWang@nuvoton.com, CHMA0@nuvoton.com, KCFENG0@nuvoton.com, mylin1@nuvoton.com, TYANG1@nuvoton.com, TYLI0@nuvoton.com, YHYANG2@nuvoton.com, YKWANG@nuvoton.com',
               description: 'Report recipients; empty = no email')
    }

    // Parameters are not exported to the environment on the first build of
    // a new job, so set the variables the shell steps use from params.
    environment {
        REPO = '/home/kwliu/openbmc-test-automation'
        VENV = '/home/kwliu/.venv-obmc'
        TARGET = "${params.TARGET ?: 'BNC'}"
        OPENBMC_HOST = "${params.OPENBMC_HOST ?: '10.11.161.136'}"
        ROBOT_EXTRA_ARGS = "${params.ROBOT_EXTRA_ARGS ?: ''}"
    }

    options {
        timeout(time: 4, unit: 'HOURS')
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '30', artifactNumToKeepStr: '10'))
    }

    stages {
        stage('Check test environment') {
            steps {
                dir('results') { deleteDir() }
                sh '''
                    set -eu
                    test -f "$REPO/data/$TARGET.py"
                    test -f "$REPO/test_lists/$TARGET/redfish_phase1"
                    test -f "$REPO/test_lists/$TARGET/intel_features"
                    test -x "$VENV/bin/robot"
                    git -C "$REPO" log --oneline -1
                '''
            }
        }

        stage('Redfish phase 1') {
            when { expression { params.RUN_REDFISH } }
            steps {
                withCredentials([usernamePassword(credentialsId: params.BMC_CREDENTIALS_ID,
                                                  usernameVariable: 'BMC_USER',
                                                  passwordVariable: 'BMC_PASS')]) {
                    runRobot('redfish', 'redfish_phase1')
                }
            }
        }

        stage('Intel platform features') {
            when { expression { params.RUN_INTEL } }
            steps {
                withCredentials([usernamePassword(credentialsId: params.BMC_CREDENTIALS_ID,
                                                  usernameVariable: 'BMC_USER',
                                                  passwordVariable: 'BMC_PASS')]) {
                    runRobot('intel', 'intel_features')
                }
            }
        }

        stage('Merge results') {
            steps {
                sh '''
                    set -eu
                    cd results
                    "$VENV/bin/rebot" --name "${TARGET}_OpenBMC" --nostatusrc \
                        -o output.xml -l log.html -r report.html -x xunit.xml \
                        */output.xml
                '''
            }
        }
    }

    post {
        always {
            junit allowEmptyResults: true, testResults: 'results/xunit.xml'
            archiveArtifacts allowEmptyArchive: true, artifacts: 'results/**'
            script {
                // Without Robot results there is nothing to report; the
                // failure is in the Jenkins console.
                if (!fileExists('results/output.xml')) {
                    return
                }
                robot(outputPath: 'results', outputFileName: 'output.xml',
                      logFileName: 'log.html', reportFileName: 'report.html',
                      passThreshold: 100.0, unstableThreshold: 0.0)
                if (params.EMAIL_TO?.trim()) {
                    // Robot Framework email template from
                    // github.com/mustafa-masetic/robot-framework-email-template
                    // (MIT), a copy is in jenkins/templates/. It must be
                    // installed in $JENKINS_HOME/email-templates: email-ext
                    // runs workspace templates in the Groovy sandbox, which
                    // rejects the template (e.g. build.result).
                    emailext(to: params.EMAIL_TO, mimeType: 'text/html',
                             subject: "${currentBuild.currentResult}: ${env.JOB_NAME} #${env.BUILD_NUMBER}",
                             body: '''${SCRIPT, template="robot_framework_template.groovy"}''')
                }
            }
        }
    }
}
