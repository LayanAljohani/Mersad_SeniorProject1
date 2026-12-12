"""Copy runnable sources/data outside cloud-synchronized Documents; never remove a database."""
import argparse,os,shutil,subprocess,sys
from pathlib import Path

SOURCE=Path(__file__).resolve().parent

def main():
    default=Path.home()/('Library/Application Support/MERSAD' if sys.platform=='darwin' else '.local/share/mersad')
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--destination',type=Path,default=default)
    args=parser.parse_args()
    target=args.destination.resolve();backend=target/'backend';data=target/'datasets'
    if backend==SOURCE:raise SystemExit('Destination must differ from source')
    if sys.platform=='darwin':
        # Official Foundation API asks iCloud to materialize evicted source artifacts.
        swift='import Foundation\nfor p in CommandLine.arguments.dropFirst() { try? FileManager.default.startDownloadingUbiquitousItem(at:URL(fileURLWithPath:p)) }\n'
        subprocess.run(['swift','-',str(SOURCE),str(SOURCE.parent/'mersad_data')],input=swift,text=True,check=True)
    target.mkdir(parents=True,exist_ok=True,mode=0o700)
    target.chmod(0o700)
    backend.mkdir(parents=True,exist_ok=True)
    for item in SOURCE.iterdir():
        if item.is_file() and (item.suffix=='.py' or item.name in {'run.sh','start-lan.sh','requirements.lock','requirements.txt','README.md','api-contract.json','validation-results.json'}):
            shutil.copy2(item,backend/item.name)
    shutil.copytree(SOURCE/'database',backend/'database',dirs_exist_ok=True)
    if (SOURCE/'fonts').exists():shutil.copytree(SOURCE/'fonts',backend/'fonts',dirs_exist_ok=True)
    data_source=SOURCE.parent/'mersad_data'
    if data_source.exists():shutil.copytree(data_source,data,dirs_exist_ok=True)
    print('Staged backend:',backend)
    print('Staged datasets:',data)
    print('Existing destination databases were not overwritten or removed.')
    print('Run with MERSAD_DATA_DIR set to the staged datasets directory; MERSAD_PYTHON may select an existing exact-lock environment.')

if __name__=='__main__':main()
