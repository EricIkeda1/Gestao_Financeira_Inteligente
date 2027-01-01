package br.com.ericikeda.gestao_financeira_inteligente

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.ViewGroup
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import org.json.JSONTokener

/**
 * Abre a página da Secretaria da Fazenda, como um navegador, e fecha sozinha quando
 * os itens aparecem. Fica à vista porque alguns estados pedem uma confirmação.
 */
class PaginaDaNota : Activity() {
    private lateinit var pagina: WebView
    private val relogio = Handler(Looper.getMainLooper())

    // A página é do governo e precisa de JavaScript; ela não recebe nada do app.
    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(guardado: Bundle?) {
        super.onCreate(guardado)
        val endereco = intent.getStringExtra("endereco")!!
        if (!confiavel(Uri.parse(endereco))) return finish()

        val aviso = TextView(this).apply {
            text = intent.getStringExtra("buscando")
            textSize = 16f
            gravity = Gravity.CENTER
            setTextColor(Color.BLACK)
            val espaco = (16 * resources.displayMetrics.density).toInt()
            setPadding(espaco, espaco, espaco, espaco)
        }
        val andamento = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal)
        andamento.isIndeterminate = true
        pagina = WebView(this).apply {
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.allowFileAccess = false
            settings.allowContentAccess = false
            webViewClient = object : WebViewClient() {
                override fun shouldOverrideUrlLoading(v: WebView, pedido: WebResourceRequest) =
                    pedido.isForMainFrame && !confiavel(pedido.url)
            }
        }
        setContentView(
            LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                fitsSystemWindows = true
                setBackgroundColor(Color.WHITE)
                addView(aviso)
                addView(andamento, LinearLayout.LayoutParams(MATCH, WRAP))
                addView(pagina, LinearLayout.LayoutParams(MATCH, 0, 1f))
            }
        )
        val html = intent.getStringExtra("html")
        if (html == null) pagina.loadUrl(endereco)
        else pagina.loadDataWithBaseURL(endereco, html, "text/html", "utf-8", null)
        relogio.postDelayed({ aviso.text = intent.getStringExtra("demorando") }, DEMORA)
        procurar(intent.getStringExtra("script")!!)
    }

    private fun procurar(script: String) {
        pagina.evaluateJavascript(script) { resultado ->
            if (isFinishing || isDestroyed) return@evaluateJavascript
            // Vem como texto JSON entre aspas, ou a palavra null.
            val nota = JSONTokener(resultado ?: "null").nextValue() as? String
            if (nota == null) {
                relogio.postDelayed({ procurar(script) }, INTERVALO)
            } else {
                setResult(RESULT_OK, Intent().putExtra(NOTA, nota))
                finish()
            }
        }
    }

    override fun onDestroy() {
        relogio.removeCallbacksAndMessages(null)
        if (::pagina.isInitialized) pagina.destroy()
        super.onDestroy()
    }

    companion object {
        const val NOTA = "nota"
        val DADOS = listOf("endereco", "script", "buscando", "demorando", "html")
        private const val INTERVALO = 400L
        private const val DEMORA = 20_000L
        private const val MATCH = ViewGroup.LayoutParams.MATCH_PARENT
        private const val WRAP = ViewGroup.LayoutParams.WRAP_CONTENT

        private fun confiavel(endereco: Uri) =
            endereco.scheme in listOf("http", "https") &&
                endereco.host.orEmpty().lowercase().endsWith(".gov.br")
    }
}
