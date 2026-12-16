import os
import CRABClient
from WMCore.Configuration import Configuration
config = Configuration()

# ============================================================
#  USER SETTINGS — edit these before submitting
# ============================================================
# Set inputType to 'MC' or 'Data'
inputType = 'Data'   # <-- 'Data' for real 2026 PbPb calibration, 'MC' for Hydjet
outfile = 'calibData.root' if inputType == 'Data' else 'calibMC.root'

username    = 'nsaha'             # your CMS username
storagesite = 'T2_CH_CERN'    # output goes to the CERN EOS heavy-ion group area (see outLFNDirBase)
workArea    = 'crab_EPcalib_PbPb2026'
data        = 'HIPhysicsRawPrime0'   # 2026 has HIPhysicsRawPrime0-59
tag         = 'Dec15'

# Dataset and run-range settings — chosen automatically by inputType
if inputType == 'Data':
    # 2026 PbPb HIRun2026A: dataset has runs 404081-404960, golden JSON certifies 404469-404926
    dataset   = f'/{data}/HIRun2026A-PromptReco-v1/MINIAOD'
    runRange  = '404469-404926'
    # Golden JSON for 2026 PbPb (54 runs, 404469-404926), from
    # /cvmfs/cms-griddata.cern.ch/cat/metadata/DC/Collisions26HI/latest/
    lumiMask  = 'Collisions26HI_5p36TeV_404337_404926_golden.json'
else:
    # 2026 PbPb MC: Hydjet Quenched MinBias MiniAODSIM (HINPbPbSpring26)
    dataset   = '/Hydjet_Quenched_MinBias_TuneCELLO_5p36TeV_pythia8/HINPbPbSpring26MiniAOD-NoPU_161X_mcRun3_2026_realistic_HI_v4-v2/MINIAODSIM'
    runRange  = None
    lumiMask  = None
# ============================================================

config.section_('General')
config.General.transferOutputs = True
config.General.transferLogs = True
config.General.workArea = workArea
config.General.requestName = f'{data}_{tag}'
config.section_('JobType')
config.JobType.outputFiles = [outfile]
config.JobType.pluginName = 'Analysis'
config.JobType.psetName = '../calibtree_cfg.py'
config.section_('Data')
config.Data.allowNonValidInputDataset = True
config.Data.publication = False
config.Data.splitting = 'LumiBased'
config.Data.unitsPerJob = 20
config.Data.totalUnits = -1
config.Data.outputDatasetTag = f'{data}_{tag}'
# CERN EOS group area: /eos/cms/store/group/phys_heavyions/<username>/GO2026/<workArea>/<PD>/<PD>_<tag>/<timestamp>/0000/
config.Data.outLFNDirBase = f'/store/group/phys_heavyions/{username}/GO2026/{workArea}/'
config.section_('User')
config.section_('Site')
config.Site.storageSite = storagesite

config.JobType.pyCfgParams = ['noprint', 'aodType=MiniAOD', 'inputType=' + inputType, 'outfile=' + outfile]
config.Data.inputDataset = dataset
config.Data.inputDBS = 'global'

# Apply run range and lumi mask when set (Data only)
if runRange is not None:
    config.Data.runRange = runRange
if lumiMask is not None:
    config.Data.lumiMask = lumiMask


