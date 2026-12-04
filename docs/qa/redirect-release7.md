# Published candidate redirect reader

On 3 December 2026, the downloaded `Scrollable.app` was launched with a new task-owned `SCROLLABLE_VAULT` and the `-finishedWelcome YES` launch argument. Through the native New Link draft, a fresh synthetic link was saved with the loopback `/start` URL. The server log showed `/start` returning 302 and `/article` returning 200. The candidate displayed the original `/start` URL in the capture and its Reader displayed the synthetic article, including “The offline paragraph survives shutdown.”

After the task-owned server stopped, the reader was closed and the same capture reopened. The live view reported that it could not load the page. Selecting Show Reader displayed the same saved paragraph and the rest of the synthetic article. This verifies an offline reopen in the running published candidate after an online save; it does not test reopening after quitting the app or a first extraction while offline.

The task-owned candidate process and server were stopped, the listening port was checked, and the synthetic vault and scratch directory were removed. No real library or permission setting was changed.
