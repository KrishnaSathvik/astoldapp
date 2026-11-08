import subprocess,pathlib,time,os,json,sqlite3,shlex
root=pathlib.Path.cwd(); evidence=root/'docs/research/as-told-final-audit/evidence/batch-1'
while True:
 try: os.kill(930,0); time.sleep(2)
 except ProcessLookupError: break
sim='F39CC887-C232-4476-8F8F-78929281E580'
subprocess.run(['xcrun','simctl','boot',sim],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
try:
 container=pathlib.Path(subprocess.check_output(['xcrun','simctl','get_app_container',sim,'com.astold.app','data'],text=True).strip())
 store=container/'Library/Application Support/default.store'
 with sqlite3.connect(store.as_uri()+'?mode=ro',uri=True) as db:
  rows=db.execute('SELECT ZTITLE,ZCREATEDAT,ZUPDATEDAT FROM ZNOTE WHERE ZDELETEDAT IS NULL ORDER BY ZCREATEDAT DESC').fetchall()
 expected={'Alaska trip idea','SwiftData migration notes','Something I remembered',None,'Random thoughts at night','Work ideas'}
 result={'store':'isolated audit simulator / Library/Application Support/default.store','rows':[{'title':t,'createdAt':c,'updatedAt':u,'unchanged':c==u} for t,c,u in rows],'expected_synthetic_fixture':len(rows)==6 and {r[0] for r in rows}==expected,'all_timestamps_unchanged':all(c==u for t,c,u in rows)}
 (evidence/'production-disk-timestamps.json').write_text(json.dumps(result,indent=2));print('Disk timestamp check:',result['expected_synthetic_fixture'],result['all_timestamps_unchanged'],flush=True)
except Exception as error:
 (evidence/'production-disk-timestamps.json').write_text(json.dumps({'verification_error':str(error)},indent=2))
cmd=['xcodebuild','test-without-building','-project','Yourly.xcodeproj','-scheme','Yourly','-configuration','Debug','-destination','platform=iOS Simulator,id='+sim,'-derivedDataPath','/private/tmp/as-told-batch1-ios','-parallel-testing-enabled','NO','-collect-test-diagnostics','never','-only-testing:YourlyTests','-resultBundlePath','/private/tmp/as-told-batch1-full-final.xcresult']
with (evidence/'full-unit.log').open('w') as log:
 log.write('$ '+shlex.join(cmd)+'\n');log.flush();p=subprocess.run(cmd,stdout=log,stderr=subprocess.STDOUT)
(evidence/'full-exit.json').write_text(json.dumps({'exit_code':p.returncode}));print('Full unit exit:',p.returncode,flush=True)
