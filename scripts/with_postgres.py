import os
import socket
import subprocess
import sys
import tempfile
import traceback

SERVER_READY = b"ready"


def answers(port):
    try:
        with socket.create_connection(("localhost", port)):
            return True
    except OSError:
        return False


def free_port_other_than(configured_port):
    while True:
        with socket.socket() as probe:
            probe.bind(("127.0.0.1", 0))
            port = probe.getsockname()[1]
        if port != configured_port:
            return port


def serve_until_released(port, ready_write, release_read):
    bindir = subprocess.check_output(["pg_config", "--bindir"], text=True).strip()
    pg_ctl = os.path.join(bindir, "pg_ctl")
    environment = {**os.environ, "LC_ALL": "en_US.UTF-8"}
    with tempfile.TemporaryDirectory(prefix="ci-postgres-") as folder:
        data = os.path.join(folder, "data")
        password_file = os.path.join(folder, "password")
        log = os.path.join(folder, "server.log")
        with open(password_file, "w") as file:
            file.write("postgres\n")
        subprocess.run(
            [
                os.path.join(bindir, "initdb"),
                "--pgdata",
                data,
                "--username=postgres",
                f"--pwfile={password_file}",
                "--auth=scram-sha-256",
                "--encoding=UTF8",
            ],
            env=environment,
            stdout=subprocess.DEVNULL,
            check=True,
        )
        server_options = (
            f"-p {port} -c listen_addresses=localhost -c unix_socket_directories=''"
        )
        try:
            started = subprocess.run(
                [pg_ctl, "-D", data, "-w", "-l", log, "-o", server_options, "start"],
                env=environment,
                stdout=subprocess.DEVNULL,
            )
            if started.returncode != 0:
                with open(log) as file:
                    sys.exit(file.read())
            os.write(ready_write, SERVER_READY)
            os.close(ready_write)
            os.read(release_read, 1)
        finally:
            subprocess.run(
                [pg_ctl, "-D", data, "-w", "-m", "immediate", "stop"],
                env=environment,
                capture_output=True,
            )


def start_throwaway_server(port):
    ready_read, ready_write = os.pipe()
    release_read, release_write = os.pipe()
    keeper = os.fork()
    if keeper == 0:
        status = 1
        try:
            os.setsid()
            os.close(ready_read)
            os.close(release_write)
            serve_until_released(port, ready_write, release_read)
            status = 0
        except SystemExit as failure:
            print(failure, file=sys.stderr)
        except BaseException:
            traceback.print_exc()
        finally:
            os._exit(status)
    os.close(ready_write)
    os.close(release_read)
    if os.read(ready_read, len(SERVER_READY)) != SERVER_READY:
        os.waitpid(keeper, 0)
        sys.exit("could not start a throwaway PostgreSQL server")
    os.close(ready_read)
    return keeper, release_write


def main(command):
    configured_port = int(os.environ.get("PGPORT") or 5432)
    if answers(configured_port):
        os.execvp(command[0], command)
    port = free_port_other_than(configured_port)
    keeper, release_write = start_throwaway_server(port)
    try:
        gate = subprocess.run(command, env={**os.environ, "PGPORT": str(port)})
    finally:
        os.close(release_write)
        os.waitpid(keeper, 0)
    sys.exit(0 if gate.returncode == 0 else 1)


if __name__ == "__main__":
    main(sys.argv[1:])
