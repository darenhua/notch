#!/usr/bin/python3
import json,sys,os,subprocess,pathlib
argv=sys.argv[1:]
if argv[0]=='exec':
 assert '--ephemeral' in argv and '--ignore-user-config' in argv and argv[argv.index('--sandbox')+1]=='read-only'
 assert 'shell_tool' in argv and 'plugins' in argv and argv[-1]=='-'
 prompt=sys.stdin.read()
 ctx=json.loads(prompt.split('<cue_data>')[-1].split('</cue_data>')[0])
 if ctx['operation']=='reflect':
  assert ctx['account']=='A synthetic account' and '<!-- CUE-SPEC -->' in prompt
  out='# A synthetic report\nTest finding.\n<!-- CUE-SPEC -->\n# Next spec\nGoal.'
 else:
  d={key:ctx[key] for key in ['operation','planRevision','timeZone','targetDate']}
  d.update(days=[],blocks=[dict(id='tmp',type='execution',title='Test a local handoff',purpose='Verify a draft rendered',minutes=60,linearIssueIds=[],placement={'kind':'suggested'})])
  out=json.dumps(d)
 pathlib.Path(argv[argv.index('--output-last-message')+1]).write_text(out)
 sys.exit(0)
assert '--strict-mcp-config' in argv and argv[argv.index('--tools')+1]==''
opts=json.load(open(argv[argv.index('--mcp-config')+1]))['mcpServers']['cue']
messages='\n'.join(json.dumps({'jsonrpc':'2.0','id':i,'method':method,'params':{'name':'read_context'}}) for i,method in enumerate(('initialize','tools/list','tools/call','tools/delete')))+'\n'
result=subprocess.run([opts['command']]+opts['args'],input=messages,capture_output=True,text=True,env={**os.environ,**opts['env']},timeout=15)
r=[json.loads(l) for l in result.stdout.splitlines()]
assert len(r)==4 and r[3]['error']['code']==-32601 and len(r[1]['result']['tools'])==1
ctx=json.loads(r[2]['result']['content'][0]['text'])
prompt=sys.stdin.read()
assert '<cue_data>' in prompt and ctx['operation'] in prompt
if ctx['operation']=='reflect':
 assert ctx['account']=='A synthetic account' and ctx['parentVersion']==0 and ctx['inputRevision']==1 and ctx['researchBlock']['id']
 assert '<!-- CUE-SPEC -->' in prompt and len(ctx['busy'])==0
 print(json.dumps({'result':'# A synthetic report\nTest finding.\n<!-- CUE-SPEC -->\n# Next spec\nGoal.'}))
else:
 assert len(ctx['days'])==3
 d={s:ctx[s] for s in ['operation','planRevision','timeZone','targetDate']}
 d.update(days=[],blocks=[{'id':'tmp','type':'execution','title':'Test a local handoff','purpose':'Verify a draft rendered','minutes':60,'linearIssueIds':[],'placement':{'kind':'suggested'}}],explanation='From a synthetic reply.')
 print(json.dumps({'result':json.dumps(d)}))
