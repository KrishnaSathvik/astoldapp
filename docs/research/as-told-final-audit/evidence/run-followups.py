import subprocess,pathlib,json,shlex,time
root=pathlib.Path.cwd(); evidence=root/'docs/research/as-told-final-audit/evidence'
project='/private/tmp/as-told-audit-harness/Yourly.xcodeproj'
runs=[]
def run(name,scheme,destination,derived,selections):
 cmd=['xcodebuild','test-without-building','-project',project,'-scheme',scheme,'-configuration','Debug','-destination',destination,'-derivedDataPath',derived,'-parallel-testing-enabled','NO','-test-timeouts-enabled','YES','-maximum-test-execution-time-allowance','120','-resultBundlePath',f'/private/tmp/as-told-final-audit-{name}.xcresult']+['-only-testing:'+s for s in selections]
 print('START '+name,flush=True)
 with (evidence/(name+'.log')).open('w') as log:
  log.write('$ '+shlex.join(cmd)+'\n'); log.flush(); start=time.time(); p=subprocess.run(cmd,stdout=log,stderr=subprocess.STDOUT)
 runs.append({'name':name,'command':cmd,'exit':p.returncode,'elapsed':time.time()-start}); (evidence/'followup-results.json').write_text(json.dumps(runs,indent=2)); print('END '+name+' exit='+str(p.returncode),flush=True)
ios='/private/tmp/as-told-final-audit-ios'; mac='/private/tmp/as-told-final-audit-mac'
small='platform=iOS Simulator,id=F39CC887-C232-4476-8F8F-78929281E580'
run('ios-focused','Yourly',small,ios,['YourlyTests/TableCellEditingFlowTests','YourlyTests/TableCellCommitLifecycleTests','YourlyTests/SyncTwoDeviceTests/aDeletionReachesTheOtherDeviceAndSurvivesThePurge','YourlyTests/AuditNoOpProbe'])
run('ios-ui-small','Yourly',small,ios,['YourlyUITests/AuditScreenshots','YourlyUITests/NavigationUITests','YourlyUITests/CalendarDayNotesUITests','YourlyUITests/NavigationHandoffUITests','YourlyUITests/VoiceRetryUITests/testAQuickVoiceFailureKeepsTheRecordingAndSaysSo','YourlyUITests/VoiceRetryUITests/testRetryTurnsTheSameRecordingIntoANote','YourlyUITests/VoiceRetryUITests/testRetryingARecoveredRecordingCreatesANote'])
run('ios-ui-max','Yourly','platform=iOS Simulator,id=227FA254-9C4A-4F1E-A997-1FB44C3F40CC',ios,['YourlyUITests/AuditScreenshots'])
for test in ['testCalendarOpensInTheWorkspace','testCreatingAFolderOpensItsEmptyList','testNewNoteInAFolderStaysInThatFolder','testSearchFromTheSidebarOpensAResultInItsFolder','testSettingsMatchesTheIPhoneAndKeepsForgetThisMacInTheMenu','testTheFileMenuOffersNewNoteVoiceNoteAndFolder','testTheStyleChooserShowsAllThreeTextStyles']:
 run('mac-single-'+test,'AsToldMacUI','platform=macOS',mac,['AsToldMacUITests/MacNewNoteControlUITests/'+test])
run('mac-screenshots','AsToldMacUI','platform=macOS',mac,['AsToldMacUITests/AuditScreenshots'])
