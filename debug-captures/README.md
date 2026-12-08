Files from the Mac for the agent on the VM, git-ignored except this README (the repository is public):

- Debug captures from the phone (a WAV plus its JSON note each), for replay with `tuner-trace`. A capture records the room.
- `mac-check.log`, written by `scripts/mac-check.sh`.

Copy them to the VM with `gcloud compute scp debug-captures/* <user>@<instance>:~/from-mac/ --zone <zone>`, or name single files (`debug-captures/mac-check.log`).
