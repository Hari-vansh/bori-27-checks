"""Publish only stage names. Private output goes to the source issue tracker."""
import hashlib, json, os, re, subprocess as sp, sys, tempfile, time
from pathlib import Path

def stage(text):
    print(text,flush=True)
    with open(os.environ['GITHUB_STEP_SUMMARY'],'a') as f:
        print('- '+text,file=f)

def api(path, data=None):
    args = ['gh','api','repos/'+repo+('/'+path if path else '')]
    if data is not None:
        args += ['--input','-']
    for i in range(3):
        p = sp.run(args,input=json.dumps(data).encode() if data else None,capture_output=True,timeout=90)
        if not p.returncode:
            return p.stdout
        code = re.search(rb'HTTP (\d{3})',p.stderr)
        status = code[1].decode() if code else 'transport'
        if data or status in ('401','403','404','422'): break
        time.sleep(2**i)
    raise RuntimeError('GitHub API '+status+' — check repository selection, token expiry, Contents read and Issues write')

def canonical_source(info, owner_id):
    # Resolve account renames on a metadata GET before issuing any POST.
    name = info.get('full_name')
    if (not owner_id.isdecimal() or str(info.get('owner', {}).get('id')) != owner_id
            or info.get('private') is not True or info.get('archived') is not False
            or not isinstance(name, str) or not re.fullmatch(r'[\w.-]+/[\w.-]+', name)):
        raise RuntimeError('Private source identity check failed')
    return name

def parts(raw):
    text = raw.decode('utf8','replace').replace('\x00','?').replace('@','＠')
    return ['    '+s.replace('\n','\n    ') for s in
            (text[n:n+10000] for n in range(0,len(text),10000))] or ['    (empty)']

def execute(src):
    return sp.run(['docker','run','--rm','--network=none','--user',f'{os.getuid()}:{os.getgid()}','--cap-drop=ALL',
        '--security-opt=no-new-privileges','--pids-limit=256','--memory=2g',
        '-v',str(src)+':/project','-w','/project','offline-checks:local',
        'bash','ci/verify.sh'],stdout=sp.PIPE,stderr=sp.STDOUT,timeout=900,
        env={'PATH':os.environ['PATH'],'HOME':os.environ['HOME']})

def run():
    global repo
    req = Path('REQUEST').read_text().strip()
    with tempfile.TemporaryDirectory() as tmp:
        src = Path(tmp)
        if req in ('selftest-pass','selftest-fail'):
            stage('Public infrastructure fixture only. No private source requested.')
            (src/'ci').mkdir()
            (src/'ci/verify.sh').write_text('echo fixture; exit '+('1' if req.endswith('fail') else '0'))
            result = execute(src)
            assert parts(b'hello\n@demo')[0]=='    hello\n    ＠demo'
            assert len(parts(b'a'*10001))==2
            if result.returncode:
                print(result.stdout.decode('utf8','replace')[-1600:])
                stage('Fixture failed with exit '+str(result.returncode))
                return 1
            stage('Fixture and log formatting passed.')
            return 0
        stage('Checking request format and private access')
        if not re.fullmatch(r'[0-9a-f]{32} [0-9a-f]{64}(?: qwen(?:-eval)?)?',req):
            raise RuntimeError('Invalid REQUEST format')
        ticket, digest, *_ = req.split()
        stage('Request '+ticket)
        repo = os.getenv('SOURCE_REPO','')
        if not re.fullmatch(r'[\w.-]+/[\w.-]+',repo) or not os.getenv('GH_TOKEN'):
            raise RuntimeError('Missing SOURCE_REPO or SOURCE_TOKEN in Actions secrets')
        repo = canonical_source(json.loads(api('')), os.getenv('GITHUB_REPOSITORY_OWNER_ID',''))
        sha = json.loads(api('commits/main'))['sha']
        if hashlib.sha256(sha.encode()).hexdigest()!=digest:
            raise RuntimeError('Source main changed. Submit a fresh request.')
        stage('Opening private report before checkout')
        body = 'Revision `'+sha+'`\n\n'+os.environ['GITHUB_SERVER_URL']+'/'+os.environ['GITHUB_REPOSITORY']+'/actions/runs/'+os.environ['GITHUB_RUN_ID']
        issue = json.loads(api('issues',dict(title='Verification '+ticket,body=body)))['number']
        def comment(s):
            api('issues/'+str(issue)+'/comments',dict(body=s))
        try:
            stage('Fetching pinned source archive')
            archive = api('tarball/'+sha)
            sp.run(['tar','-xz','--strip-components=1','-C',tmp],input=archive,check=True,capture_output=True)
            stage('Running isolated checks with networking disabled')
            result = execute(src)
            output,code = result.stdout,result.returncode
        except sp.TimeoutExpired as exc:
            output,code = (exc.stdout or b'')+b'\nTimeout',124
        except Exception as exc:
            output,code = str(exc).encode(),125
        stage('Saving private run output')
        chunks = parts(output)
        for n,chunk in enumerate(chunks,1):
            comment(f'Log {n}/{len(chunks)}\n\n'+chunk)
        comment(f'Completed with exit {code}. Saved {len(chunks)} log sections.')
        stage('Private log saved. Exit '+str(code))
        return int(code!=0)
try:
    sys.exit(run())
except Exception as exc:
    reason = str(exc) if type(exc)==RuntimeError else type(exc).__name__
    stage('Bridge stopped: '+reason)
    print('::error::'+reason)
    sys.exit(2)
