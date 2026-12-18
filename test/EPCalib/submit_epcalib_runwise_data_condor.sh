#!/bin/bash
# Submit the run-wise EPCalib jobs to HTCondor on CERN lxplus
# Usage (from a shell where `cmsenv` was done and a grid proxy exists):
#     ./submit_epcalib_runwise_data_condor.sh


# ===================== USER SETTINGS (edit these) =====================
# Your CERN username: outputs go to your folder in the HI EOS quota.
EP_USER=nsaha
# Tag of this production (date + version, e.g. Dec16_v2). Change it for every new
EP_TAG=Dec18_v1
# Output area on EOS (HI group quota): .../GO2026/EP2024_<EP_TAG>
OUT_BASE=/eos/cms/store/group/phys_heavyions/${EP_USER}/GO2026/EP2024_${EP_TAG}
# Input file list for EPCalib: one file per line, full paths (root://... URLs) are written
INLIST=inputFiles_PbPb2024_MB01_wEra.lis
# 2024 PbPb runs to calibrate (same 20 runs as the Slurm script and create_db_runwise.sh)
RUNS_ARRAY=(388468 388475 388476 388574 388575 388577 388583 388613 388620 388622 388710 388711 388713 388733 388735 388737 388741 388750 388769 388784)
# =======================================================================

# This one script does both jobs (like the Slurm version):
#   ./submit_epcalib_runwise_data_condor.sh              -> submit mode (run by you)
#   ./submit_epcalib_runwise_data_condor.sh --job RUN DIR -> job mode (run by HTCondor)
if [ "$1" = "--job" ]; then
    MODE=job; RUN=$2; WORKDIR=$3
    cd "$WORKDIR" || exit 1
else
    MODE=submit
    cd "$(dirname "$(readlink -f "$0")")" || exit 1
    WORKDIR=$PWD
fi
SELF=submit_epcalib_runwise_data_condor.sh
# make the list path absolute (jobs run from the same directory, but be explicit)
case "$INLIST" in /*) ;; *) INLIST=${WORKDIR}/${INLIST} ;; esac

# The submit file and the condor event log stay on AFS (next to the scripts); results and
# per-run job logs go to OUT_BASE on EOS.
LOCAL_BASE=${WORKDIR}/condor_EP2024_${EP_TAG}
JOB_FLAVOUR=${JOB_FLAVOUR:-workday}      # espresso, microcentury, longlunch (2h), workday (8h), ...

# ======================= JOB MODE (runs on the condor worker) =======================
if [ "$MODE" = "job" ]; then
    # Job log goes to the output area on EOS: <OUT_BASE>/logs/EPCalib_<run>.log (stdout+stderr)
    mkdir -p "${OUT_BASE}/logs"
    exec > >(tee "${OUT_BASE}/logs/EPCalib_${RUN}.log") 2>&1
    echo "Host: $(hostname)   Run: ${RUN}   Date: $(date)"
    echo "Proxy: ${X509_USER_PROXY}"; voms-proxy-info -timeleft 2>/dev/null

    # CMSSW / ROOT environment (cmsenv of the release this directory belongs to)
    source /cvmfs/cms.cern.ch/cmsset_default.sh
    cd "${WORKDIR}/../../../../" || exit 1          # .../CMSSW_14_1_0/src
    eval $(scramv1 runtime -sh)
    cd "${WORKDIR}" || exit 1
    command -v root > /dev/null || { echo "FATAL ERROR: root not found after cmsenv"; exit 1; }
    [ -f "EPCalib_C.so" ] || { echo "FATAL ERROR: EPCalib_C.so missing; submit with ./${SELF}"; exit 1; }

    OUT_DIR=${OUT_BASE}/output
    RESCOR_DIR=${OUT_BASE}/Rescor_${RUN}
    mkdir -p ${OUT_DIR} ${RESCOR_DIR}

    echo "============================================="
    echo "Starting calibration for Run: ${RUN}"
    echo "============================================="

    root -b -q "EPCalib.C(${RUN}, ${RUN}, \"${INLIST}\", \"${OUT_DIR}/tmp_${RUN}.root\", \"${OUT_DIR}/ep_${RUN}.root\", \"${OUT_DIR}/offset_${RUN}.root\", \"${RESCOR_DIR}\")"
    STATUS=$?

    echo "============================================="
    echo "Finished calibration for Run: ${RUN}  (exit status ${STATUS})"
    echo "============================================="
    exit ${STATUS}
fi
# ====================================================================================

if [ ${#RUNS_ARRAY[@]} -eq 0 ]; then
    echo "FATAL ERROR: RUNS_ARRAY is empty. Fill in the run list in this script."
    exit 1
fi
RUNS="${RUNS_ARRAY[*]}"
if [ ! -f "$INLIST" ]; then
    echo "FATAL ERROR: input list '$INLIST' not found."
    exit 1
fi

# --- grid proxy: condor needs it in a file on AFS (not only in /tmp) ---
TMP_PROXY=${X509_USER_PROXY:-/tmp/x509up_u$(id -u)}
HOME_PROXY=$HOME/x509up_u$(id -u)
TIME_LEFT=$(voms-proxy-info -file "$TMP_PROXY" -timeleft 2>/dev/null || echo 0)
if [ "${TIME_LEFT:-0}" -lt 36000 ]; then
    echo "FATAL ERROR: proxy $TMP_PROXY has less than 10 hours left (${TIME_LEFT:-0} s)."
    echo "Run: voms-proxy-init -voms cms -valid 168:00"
    exit 1
fi
cp "$TMP_PROXY" "$HOME_PROXY" && chmod 600 "$HOME_PROXY"
echo "Proxy copied to $HOME_PROXY (~$(( TIME_LEFT / 3600 )) hours left)"

# --- ROOT from the cmsenv ---
if ! command -v root > /dev/null; then
    echo "FATAL ERROR: root not found. Run cmsenv first."
    exit 1
fi

# --- compile the macro once, here, before submitting ---
if [ ! -f "EPCalib_C.so" ] || [ "EPCalib.C" -nt "EPCalib_C.so" ]; then
    echo "Compiling EPCalib.C ..."
    root -b -l -q -e ".L EPCalib.C+" > /dev/null 2>&1
    if [ ! -f "EPCalib_C.so" ]; then
        echo "FATAL ERROR: compilation failed. Run: root -b -l -q -e '.L EPCalib.C+'"
        exit 1
    fi
fi

mkdir -p "$LOCAL_BASE"
if ! mkdir -p "$OUT_BASE/output"; then
    echo "FATAL ERROR: cannot create $OUT_BASE/output (check EP_USER and your write access to the HI EOS area)."
    exit 1
fi
chmod +x "${SELF}"

# --- write the condor submit description ---
SUB=${LOCAL_BASE}/epcalib_runwise.sub
cat > "$SUB" <<EOF
universe                = vanilla
executable              = ${WORKDIR}/${SELF}
arguments               = --job \$(RUN) ${WORKDIR}
x509userproxy           = ${HOME_PROXY}
use_x509userproxy       = true
should_transfer_files   = NO
output                  = /dev/null
error                   = /dev/null
log                     = ${LOCAL_BASE}/EPCalib_\$(ClusterId).condor.log
request_cpus            = 1
request_memory          = 3 GB
+JobFlavour             = "${JOB_FLAVOUR}"
MY.SendCredential       = True
queue RUN in (${RUNS})
EOF

echo "Runs: ${RUNS}"
echo "Input list: ${INLIST} ($(wc -l < "$INLIST") files)"
echo "Output: ${OUT_BASE}"
echo "Submit file: ${SUB}"

if [ "${DRYRUN:-0}" = "1" ]; then
    echo "DRYRUN=1: not submitting. Submit with: condor_submit ${SUB}"
    exit 0
fi
condor_submit "$SUB"
