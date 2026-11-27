// Referencia de la oficina virtual de Cauce Work.
// Origen: AppTrabajadoresDemo/src/cpp/financeservice.cpp (fac2269 y 8906d33).
// Extracto de FinanceService con la lista de RPC limitada a la oficina.
// Conserva las dependencias de Qt, AuthSession y JNI del cliente original.

bool FinanceService::call(const QString &tag, const QString &rpc, const QVariantMap &params)
{
    static const QRegularExpression allowed(QStringLiteral("^(get_my_work_office|create_work_office|update_work_office"
                                                           "|set_work_member_role|save_my_work_avatar|set_work_room)_v[0-9]{2}$"));
    if (!allowed.match(rpc).hasMatch()) {
        emit callFinished(tag, false, QVariant(), QStringLiteral("Operación no permitida."));
        return false;
    }
    auto *api = m_context ? m_context->supabase() : nullptr;
    auto *auth = m_context ? m_context->auth() : nullptr;
    if (!api || !auth || auth->accessToken().isEmpty()) {
        emit callFinished(tag, false, QVariant(), QStringLiteral("Inicia sesión para entrar a la oficina."));
        return false;
    }
    QNetworkReply *reply = api->nam()->post(api->makeRequest(api->restUrl(QStringLiteral("rpc/") + rpc), auth->accessToken()),
                                            QJsonDocument(QJsonObject::fromVariantMap(params)).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply, tag]() {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QByteArray body = reply->readAll();
        const QJsonDocument doc = QJsonDocument::fromJson(body.isEmpty() ? QByteArrayLiteral("null") : body);
        if (reply->error() != QNetworkReply::NoError || status >= 400) {
            const QString code = doc.object().value(QStringLiteral("code")).toString();
            QString text = QStringLiteral("No se pudo completar la operación de oficina.");
            if (status == 0 || reply->error() == QNetworkReply::HostNotFoundError || reply->error() == QNetworkReply::TimeoutError)
                text = QStringLiteral("Sin conexión con el servidor.");
            else if (code == QLatin1String("PGRST202"))
                text = QStringLiteral("El servidor aún no tiene esta operación de oficina.");
            emit callFinished(tag, false, QVariant(), text);
            return;
        }
        emit callFinished(tag, true, doc.toVariant(), QString());
    });
    return true;
}

// Logo de la oficina: la imagen elegida se reduce (lado mayor maxPx) y se devuelve como data URL PNG.
QString FinanceService::imageToDataUrl(const QString &fileUrl, int maxPx) const
{
    const QUrl url(fileUrl);
    QImage image(url.isLocalFile() ? url.toLocalFile() : fileUrl);
    if (image.isNull()) return QString();
    if (qMax(image.width(), image.height()) > maxPx)
        image = image.scaled(maxPx, maxPx, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    QByteArray bytes;
    QBuffer buffer(&bytes);
    buffer.open(QIODevice::WriteOnly);
    image.save(&buffer, "PNG");
    return QStringLiteral("data:image/png;base64,") + QString::fromLatin1(bytes.toBase64());
}

bool FinanceService::workCallToken(const QString &tag, const QString &room)
{
    static const QRegularExpression ok(QStringLiteral("^(prox:[a-z0-9-]{3,64}|room:[a-z0-9_-]{2,40})$"));
    if (!ok.match(room).hasMatch()) { emit callFinished(tag, false, QVariant(), QStringLiteral("Sala no válida.")); return false; }
    auto *api = m_context ? m_context->supabase() : nullptr;
    auto *auth = m_context ? m_context->auth() : nullptr;
    if (!api || !auth || auth->accessToken().isEmpty()) { emit callFinished(tag, false, QVariant(), QStringLiteral("Inicia sesión para hablar.")); return false; }
    QNetworkRequest request(QUrl(api->projectUrl() + QStringLiteral("/functions/v1/work-livekit-token")));
    request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    request.setRawHeader("Authorization", "Bearer " + auth->accessToken().toUtf8());
    request.setRawHeader("apikey", api->makeRequest(api->restUrl(QStringLiteral("x")), auth->accessToken()).rawHeader("apikey"));
    QNetworkReply *reply = api->nam()->post(request, QJsonDocument(QJsonObject{{QStringLiteral("room"), room}}).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply, tag]() {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QJsonDocument doc = QJsonDocument::fromJson(reply->readAll());
        if (reply->error() != QNetworkReply::NoError || status >= 400) {
            QString text = QStringLiteral("No se pudo entrar a la llamada.");
            if (status == 0) text = QStringLiteral("Sin conexión con el servidor.");
            else if (status == 403) text = QStringLiteral("No tienes acceso a esta sala.");
            else if (status == 500 && doc.object().value(QStringLiteral("error")).toString().contains(QLatin1String("LIVEKIT")))
                text = QStringLiteral("El servidor de llamadas aún no está configurado.");
            emit callFinished(tag, false, QVariant(), text);
            return;
        }
        emit callFinished(tag, true, doc.toVariant(), QString());
    });
    return true;
}

#ifdef Q_OS_ANDROID
namespace {
QPointer<FinanceService> s_workCallTarget;
bool s_workCallRegistered = false;
void JNICALL workCallCallback(JNIEnv *env, jclass, jint kind, jstring text)
{
    QString value;
    if (text) { const char *c = env->GetStringUTFChars(text, nullptr); value = QString::fromUtf8(c); env->ReleaseStringUTFChars(text, c); }
    const QPointer<FinanceService> target = s_workCallTarget;
    if (!target) return;
    QMetaObject::invokeMethod(target.data(), [target, kind, value]() { if (target) emit target->workCall(int(kind), value); }, Qt::QueuedConnection);
}
bool registerWorkCall()
{
    if (s_workCallRegistered) return true;
    QJniEnvironment env;
    const JNINativeMethod methods[] = { { "onCall", "(ILjava/lang/String;)V", reinterpret_cast<void *>(workCallCallback) } };
    s_workCallRegistered = env.registerNativeMethods("com/ingema/ingeplus/InGeWorkCall", methods, 1);
    env.checkAndClearExceptions();
    return s_workCallRegistered;
}
} // namespace
#endif

bool FinanceService::workCallConnect(const QString &url, const QString &token, const QString &room, bool mic)
{
#ifdef Q_OS_ANDROID
    if (!registerWorkCall()) return false;
    s_workCallTarget = this;
    const QJniObject context = QNativeInterface::QAndroidApplication::context();
    QJniObject::callStaticMethod<void>("com/ingema/ingeplus/InGeWorkCall", "connect",
        "(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Z)V", context.object(),
        QJniObject::fromString(url).object<jstring>(), QJniObject::fromString(token).object<jstring>(),
        QJniObject::fromString(room).object<jstring>(), jboolean(mic));
    QJniEnvironment env;
    return !env.checkAndClearExceptions();
#else
    Q_UNUSED(url) Q_UNUSED(token) Q_UNUSED(room) Q_UNUSED(mic)
    return false;
#endif
}

void FinanceService::workCallLeave()
{
#ifdef Q_OS_ANDROID
    const QJniObject context = QNativeInterface::QAndroidApplication::context();
    QJniObject::callStaticMethod<void>("com/ingema/ingeplus/InGeWorkCall", "leave", "(Landroid/content/Context;)V", context.object());
    QJniEnvironment env; env.checkAndClearExceptions();
#endif
}

void FinanceService::workCallMic(bool on)
{
#ifdef Q_OS_ANDROID
    QJniObject::callStaticMethod<void>("com/ingema/ingeplus/InGeWorkCall", "setMic", "(Z)V", jboolean(on));
    QJniEnvironment env; env.checkAndClearExceptions();
#else
    Q_UNUSED(on)
#endif
}

void FinanceService::workCallCamera(bool on)
{
#ifdef Q_OS_ANDROID
    const QJniObject context = QNativeInterface::QAndroidApplication::context();
    QJniObject::callStaticMethod<void>("com/ingema/ingeplus/InGeWorkCall", "setCamera", "(Landroid/content/Context;Z)V", context.object(), jboolean(on));
    QJniEnvironment env; env.checkAndClearExceptions();
#else
    Q_UNUSED(on)
#endif
}

void FinanceService::workCallScreen(bool on)
{
#ifdef Q_OS_ANDROID
    if (on) {
        const QJniObject activity = QNativeInterface::QAndroidApplication::context();
        QJniObject::callStaticMethod<void>("com/ingema/ingeplus/InGeWorkCall", "requestScreenShare", "(Landroid/app/Activity;)V", activity.object());
    } else {
        QJniObject::callStaticMethod<void>("com/ingema/ingeplus/InGeWorkCall", "stopScreenShare", "()V");
    }
    QJniEnvironment env; env.checkAndClearExceptions();
#else
    Q_UNUSED(on)
#endif
}

void FinanceService::workCallVideoPanel(bool visible, int topPx)
{
#ifdef Q_OS_ANDROID
    const QJniObject activity = QNativeInterface::QAndroidApplication::context();
    QJniObject::callStaticMethod<void>("com/ingema/ingeplus/InGeWorkCall", "setVideoPanel", "(Landroid/app/Activity;ZI)V", activity.object(), jboolean(visible), jint(topPx));
    QJniEnvironment env; env.checkAndClearExceptions();
#else
    Q_UNUSED(visible) Q_UNUSED(topPx)
#endif
}

void FinanceService::workOfficeService(bool on)
{
#ifdef Q_OS_ANDROID
    const QJniObject context = QNativeInterface::QAndroidApplication::context();
    if (on) QJniObject::callStaticMethod<void>("com/ingema/ingeplus/InGeWorkService", "start", "(Landroid/content/Context;Z)V", context.object(), jboolean(false));
    else QJniObject::callStaticMethod<void>("com/ingema/ingeplus/InGeWorkService", "stop", "(Landroid/content/Context;)V", context.object());
    QJniEnvironment env; env.checkAndClearExceptions();
#else
    Q_UNUSED(on)
#endif
}
