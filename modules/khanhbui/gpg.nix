{
  users.khanhbui.home.base = {
    programs.gpg = {
      enable = true;
      publicKeys = [
        {
          text = ''
            -----BEGIN PGP PUBLIC KEY BLOCK-----

            mDMEash4qhYJKwYBBAHaRw8BAQdAQMunDjLC5Y1kob6syVXr22/Ol8WqSmE/JqnP
            7mYv1pe0RlR1YW4gS2hhbmggQnVpIChGcmFtZXdvcmsgMTMgUHJvIFNpZ25pbmcg
            S2V5KSA8dHVhbmtoYW5oYjAwQGdtYWlsLmNvbT6IlAQTFgoAPBYhBIvBq//+6ml1
            h7omjzwWucWIQhTxBQJqyHiqAhsDBQkDwmcABAsJCAcEFQoJCAUWAgMBAAIeAQIX
            gAAKCRA8FrnFiEIU8VJqAQCjZ3TRIX5b6nTUbQUNsXFLlU2qytmvDCTS1fdaHryz
            iAEAosHx0Rw2sTTopJVmPY0mZUG82giiZ1DOsHZRYqkkIAa0IGtibm9wcm8gPHR1
            YW5raGFuaGIwMEBnbWFpbC5jb20+iJQEExYKADwWIQSLwav//uppdYe6Jo88FrnF
            iEIU8QUCawAH0QIbAwUJA8JnAAQLCQgHBBUKCQgFFgIDAQACHgECF4AACgkQPBa5
            xYhCFPE5hgEAwxYKcoMNHqd9L9lZmL+vt7V7X/PkdfSHpRPV0L3+pMEBANvZRdUK
            Qc+NmoLDVtORieeyS8FdWRgx8fjTrU/Hb+cKuDgEash4qhIKKwYBBAGXVQEFAQEH
            QIcfZNQrTrAGsgrENIQtPbdlrACPaik6rdSDoGjQqWN4AwEIB4h+BBgWCgAmFiEE
            i8Gr//7qaXWHuiaPPBa5xYhCFPEFAmrIeKoCGwwFCQPCZwAACgkQPBa5xYhCFPEt
            bQD/SuTGKq8AEIvCL4pVPbKW+c8k3OorPB6cEK1knovBjlUA/0l9tYqz3n63JLMD
            9hvbL4X/z5hqBNWgTuscefo6q24N
            =jMIG
            -----END PGP PUBLIC KEY BLOCK-----
          '';
          trust = "ultimate";
        }
      ];
    };
  };

  users.khanhbui.home.gui =
    hmArgs@{ pkgs, ... }:
    {
      services.gpg-agent = {
        enable = true;
        # TODO: gpg forwarding to avoid needing pinentry-curses on the host machine
        pinentry.package = hmArgs.pkgs.pinentry-qt;
        enableExtraSocket = true;
      };
    };
}
